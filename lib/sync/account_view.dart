import 'dart:async';

import 'package:flutter/material.dart';

import '../ui/deck_components.dart';
import 'sync_owner.dart';
import 'privacy_policy_link.dart';
import 'device_view.dart';
import 'sync_origin.dart';
import 'sync_cycle.dart';
import 'sync_merge.dart';
import 'sync_wire.dart';
import '../domain/models.dart';
import 'sync_recovery.dart';
import 'sync_key_transfer.dart';
import 'sync_qr_camera.dart';
import 'sync_qr_view.dart';

String _recoveryError(String? code) => switch (code) {
  'INVALID_ARGUMENT' => 'Ключ не подходит или данные хранилища повреждены.',
  'PROTECTION_UNAVAILABLE' => 'Локальная защита недоступна. Повторите попытку.',
  'AUTH_REQUIRED' => 'Сначала войдите в аккаунт.',
  'CONFLICT' => 'Хранилище изменилось. Проверьте его заново.',
  'CLEANUP_REQUIRED' => 'Ожидающие локальные данные используют другой ключ. Сначала выберите их сохранение или импорт в управлении аккаунтом.',
  'CONTENT_UPDATE_REQUIRED' =>
    'Для этого хранилища нужна новая версия приложения.',
  'NETWORK_ERROR' ||
  'TIMEOUT' => 'Сервис недоступен. Локальные данные сохранены.',
  _ => 'Не удалось открыть хранилище. Локальные данные не изменены.',
};

/// C02/C03/C10/C11/C12/C13/C14/C16/C17/C18/C24 recovery section. Account/login,
/// consent, conflicts and devices compose around this in their own story tasks.
class SyncRecoveryView extends StatefulWidget {
  const SyncRecoveryView({
    super.key,
    required this.owner,
    this.platform = 'windows',
    this.createCameraDriver,
  });
  final SyncVaultOwner owner;
  final String platform;
  final SyncQrCameraDriver Function()? createCameraDriver;
  @override
  State<SyncRecoveryView> createState() => _SyncRecoveryViewState();
}

class _SyncRecoveryViewState extends State<SyncRecoveryView>
    with WidgetsBindingObserver {
  StreamSubscription<SyncVaultView>? _subscription;
  final _routes = <(SyncVaultOwner, DialogRoute<void>, NavigatorState)>{};
  bool _busy = false;
  bool _qrError = false;
  bool _needsFocus = false;
  int _qrIntent = 0;
  bool get _foreground =>
      (widget.platform != 'windows' &&
          WidgetsBinding.instance.lifecycleState == null) ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _qrIntent++;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _listen();
  }

  void _listen() {
    final owner = widget.owner;
    _subscription = owner.changes.listen((view) {
      if (!mounted || owner != widget.owner) return;
      if (view.phase == SyncVaultPhase.unavailable ||
          view.phase == SyncVaultPhase.ready)
        _closeRoutes();
      setState(() {});
    });
  }

  void _closeRoutes() {
    final routes = List.of(_routes);
    _routes.clear();
    for (final (owner, _, _) in routes) {
      if (owner.view.phase == SyncVaultPhase.unlocking) owner.lock();
    }
    if (routes.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final (_, route, navigator) in routes) {
        if (route.isActive && navigator.mounted) navigator.removeRoute(route);
      }
    });
  }

  void _cancelPending(SyncVaultOwner owner) {
    if (_busy &&
        {
          SyncVaultPhase.checking,
          SyncVaultPhase.unlocking,
        }.contains(owner.view.phase))
      owner.lock();
  }

  @override
  void didUpdateWidget(SyncRecoveryView old) {
    super.didUpdateWidget(old);
    if (old.owner != widget.owner) {
      _qrIntent++;
      unawaited(_subscription?.cancel());
      _closeRoutes();
      _cancelPending(old.owner);
      _busy = false;
      _needsFocus = false;
      _listen();
    }
  }

  @override
  void dispose() {
    _qrIntent++;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _closeRoutes();
    _cancelPending(widget.owner);
    super.dispose();
  }

  Future<void> _inspect() async {
    if (_busy) return;
    final owner = widget.owner;
    setState(() => _busy = true);
    try {
      await owner.inspect();
    } catch (_) {
      /* Safe owner error projection. */
    } finally {
      if (mounted && owner == widget.owner) setState(() => _busy = false);
    }
  }

  Future<void> _qr({required bool scan, bool paste = false}) async {
    if (_busy) return;
    if (!_foreground) {
      if (widget.platform == 'windows') {
        setState(() {
          _needsFocus = true;
          _qrError = false;
        });
      }
      return;
    }
    final intent = ++_qrIntent;
    final owner = widget.owner, navigator = Navigator.of(context);
    final generation = owner.actionGeneration;
    setState(() {
      _busy = true;
      _needsFocus = false;
      _qrError = false;
    });
    SyncKeyTransfer? transfer;

    try {
      final capture = scan || paste ? owner.captureQrImport() : null;
      if (!scan && !paste) transfer = await owner.exportQr();
      if (!mounted ||
          owner != widget.owner ||
          owner.actionGeneration != generation ||
          (intent != _qrIntent || !_foreground))
        return;
      final secret = transfer;
      final route = DialogRoute<void>(
        context: context,
        builder: (_) => SyncQrDialog(
          owner: owner,
          transfer: secret,
          capture: capture,
          canDisplay: scan || paste
              ? null
              : () =>
                    mounted &&
                    owner == widget.owner &&
                    intent == _qrIntent &&
                    _foreground,
          createCameraDriver: widget.createCameraDriver,
          manual: paste,
        ),
      );
      final entry = (owner, route, navigator);
      _routes.add(entry);
      try {
        await navigator.push(route);
      } finally {
        _routes.remove(entry);
      }
    } catch (_) {
      if (mounted && owner == widget.owner) setState(() => _qrError = true);
    } finally {
      transfer?.dispose();
      if (mounted && owner == widget.owner) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.owner.view;
    final message = switch (view.phase) {
      SyncVaultPhase.unavailable => 'Хранилище ещё не проверено.',
      SyncVaultPhase.checking => 'Проверяем защищённое хранилище…',
      SyncVaultPhase.locked => 'На подключённом устройстве откройте «Передать ключ». Войдите в тот же аккаунт на обоих устройствах.',
      SyncVaultPhase.unlocking => 'Разблокировка хранилища…',
      SyncVaultPhase.ready => 'Хранилище разблокировано.',
      SyncVaultPhase.error => _recoveryError(view.errorCode),
    };
    return DeckFormSection(
      title: 'Ключ хранилища',
      children: [
        DeckStatus(
          label: message,
          tone: view.phase == SyncVaultPhase.error
              ? DeckTone.error
              : view.phase == SyncVaultPhase.ready
              ? DeckTone.success
              : DeckTone.neutral,
        ),
        const Text(
          'Ключ хранится на ваших устройствах. Если потерять все копии, вход через VK ID не восстановит данные. После разблокировки данные из облака загрузятся автоматически, если на новом устройстве нет серверов, карточек ПО, групп и тегов.',
        ),
        if (_needsFocus)
          const DeckNotice(
            message: 'Активируйте окно ServerDeck и нажмите кнопку ещё раз.',
            tone: DeckTone.error,
          ),
        if (_qrError)
          const DeckNotice(
            message: 'Не удалось подготовить передачу ключа. Завершите первую синхронизацию и проверьте хранилище.',
            tone: DeckTone.error,
          ),
        DeckActions(
          children: [
            if (view.phase == SyncVaultPhase.ready)
              DeckButton(
                onPressed: _busy ? null : () => _qr(scan: false),
                child: const Text('Передать ключ'),
              ),
            if (widget.platform == 'android' &&
                (view.phase == SyncVaultPhase.locked ||
                    view.phase == SyncVaultPhase.error &&
                        (view.revision ?? 0) > 0))
              DeckButton(
                onPressed: _busy ? null : () => _qr(scan: true),
                child: const Text('Сканировать QR'),
              ),
            if (view.phase == SyncVaultPhase.ready && view.revision == 0 ||
                {
                  SyncVaultPhase.unavailable,
                  SyncVaultPhase.error,
                }.contains(view.phase))
              DeckButton(
                onPressed: _busy ? null : _inspect,
                child: const Text('Проверить хранилище'),
              ),
            if (view.phase == SyncVaultPhase.locked ||
                view.phase == SyncVaultPhase.error && (view.revision ?? 0) > 0)
              DeckButton(
                onPressed: _busy ? null : () => _qr(scan: false, paste: true),
                child: const Text('Ввести ключ'),
              ),
            if ({
              SyncVaultPhase.checking,
              SyncVaultPhase.unlocking,
            }.contains(view.phase))
              DeckButton(
                onPressed: widget.owner.lock,
                child: const Text('Отменить'),
              ),
          ],
        ),
      ],
    );
  }
}

String _authError(String? code) => switch (code) {
  'NETWORK_ERROR' ||
  'TIMEOUT' => 'Сервис недоступен. Локальные данные сохранены.',
  'BROWSER_UNAVAILABLE' =>
    'Вход отменён или браузер не вернул результат. Повторите вход через VK ID.',
  'access_denied' => 'Подключение не подтверждено в браузере.',
  'expired_token' => 'Время подтверждения истекло. Начните вход заново.',
  'device_limit' => 'Достигнут лимит устройств. Проверьте устройства в вебе.',
  'PROTECTION_UNAVAILABLE' =>
    'Локальная защита недоступна. Повторите вход после её восстановления.',
  'CONFLICT' => 'Привязка аккаунта изменилась. Проверьте состояние заново.',
  'INVALID_ARGUMENT' => 'Ответ сервиса не подходит. Проверьте адрес сервиса.',
  _ => 'Не удалось завершить вход. Локальные данные сохранены.',
};

bool _loginInProgress(SyncAuthPhase phase) => {
  SyncAuthPhase.starting,
  SyncAuthPhase.awaitingApproval,
  SyncAuthPhase.protecting,
}.contains(phase);

enum AccountSection {
  account('Аккаунт', Icons.person_outline),
  sync('Синхронизация', Icons.sync),
  devices('Устройства', Icons.devices_outlined);

  const AccountSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// The Android subpage stays mounted while the account changes underneath it.
class SyncDetailsView extends StatelessWidget {
  const SyncDetailsView({
    super.key,
    required this.owner,
    required this.platform,
  });
  final SyncOwner owner;
  final String platform;

  @override
  Widget build(BuildContext context) => StreamBuilder<SyncAuthView>(
    stream: owner.changes,
    builder: (_, _) {
      if (owner.view.phase != SyncAuthPhase.signedIn) {
        return const DeckNotice(
          title: 'Синхронизация недоступна',
          message: 'Проверьте вход в разделе «Аккаунт».',
        );
      }
      final cycle = owner.cycle;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SyncRecoveryView(owner: owner.vault, platform: platform),
          const Divider(height: 32),
          if (cycle != null)
            SyncStatusView(owner: cycle)
          else
            const DeckStatus(label: 'Сведения об обмене пока недоступны.'),
        ],
      );
    },
  );
}

/// C02/C03/C10/C11/C13/C17/C18 account section around the C24 recovery/choice flow.
/// Closing a view cancels only its unfinished login, never a running sync cycle.
class SyncAccountView extends StatefulWidget {
  const SyncAccountView({
    super.key,
    required this.owner,
    required this.platform,
    required this.defaultDeviceName,
    this.section = AccountSection.account,
  });
  final SyncOwner owner;
  final String platform, defaultDeviceName;
  final AccountSection section;
  @override
  State<SyncAccountView> createState() => _SyncAccountViewState();
}

class _SyncAccountViewState extends State<SyncAccountView> {
  final _name = TextEditingController();
  StreamSubscription<SyncAuthView>? _subscription;
  bool _busy = false, _restoring = true, _startedLogin = false;
  String? _error;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _bind();
  }

  void _bind() {
    _generation++;
    _busy = false;
    _restoring = true;
    _error = null;
    _startedLogin = false;
    _name.text = widget.defaultDeviceName;
    final owner = widget.owner;
    _subscription = owner.changes.listen((view) {
      if (!mounted || owner != widget.owner) return;
      if (!_loginInProgress(owner.view.phase) &&
          !owner.hasPendingLogin &&
          !_busy)
        _startedLogin = false;
      setState(() {});
    });
    unawaited(_restore(owner, _generation));
  }

  Future<void> _restore(SyncOwner owner, int generation) async {
    try {
      await owner.restoreSession();
    } catch (_) {
      if (mounted && owner == widget.owner && generation == _generation)
        setState(
          () => _error = 'Не удалось прочитать состояние аккаунта. Локальные данные сохранены.',
        );
    } finally {
      if (mounted && owner == widget.owner && generation == _generation)
        setState(() => _restoring = false);
    }
  }

  void _cancelOwnedLogin(SyncOwner owner) {
    // beginLogin can still await restoration before publishing a login phase.
    if (_startedLogin &&
        (_busy || owner.hasPendingLogin || _loginInProgress(owner.view.phase)))
      owner.cancelLogin();
    _startedLogin = false;
  }

  @override
  void didUpdateWidget(SyncAccountView old) {
    super.didUpdateWidget(old);
    if (old.owner != widget.owner) {
      unawaited(_subscription?.cancel());
      _cancelOwnedLogin(old.owner);
      _bind();
    }
  }

  @override
  void dispose() {
    _generation++;
    unawaited(_subscription?.cancel());
    _cancelOwnedLogin(widget.owner);
    _name.dispose();
    super.dispose();
  }

  SyncServiceOrigin? get _loginOrigin =>
      widget.owner.repository.domain.read((r) {
        final state = r.syncState;
        if (!state.enabled) return serverDeckOrigin;
        final saved = state.serviceOrigin;
        if (saved == null) return null;
        try {
          return SyncServiceOrigin(saved);
        } on OperationFailure {
          return null;
        }
      });

  bool get _validName {
    try {
      SyncWire.deviceName(_name.text.trim());
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _login() async {
    final origin = _loginOrigin;
    if (origin == null ||
        _busy ||
        _restoring ||
        !_validName ||
        !{'windows', 'android'}.contains(widget.platform))
      return;
    final owner = widget.owner, generation = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      _startedLogin = true;
    });
    try {
      await owner.beginLogin(
        origin: origin,
        platform: widget.platform,
        name: _name.text.trim(),
      );
    } catch (_) {
      if (mounted && owner == widget.owner && generation == _generation)
        setState(() => _error = _authError(owner.view.errorCode));
    } finally {
      if (mounted && owner == widget.owner && generation == _generation)
        setState(() => _busy = false);
    }
  }

  void _cancel() {
    _generation++;
    widget.owner.cancelLogin();
    setState(() {
      _busy = false;
      _startedLogin = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.section == AccountSection.devices) {
      return SyncDeviceView(owner: widget.owner);
    }
    if (widget.section == AccountSection.sync) {
      return SyncDetailsView(owner: widget.owner, platform: widget.platform);
    }
    final view = widget.owner.view;
    final inProgress =
        _loginInProgress(view.phase) ||
        view.phase == SyncAuthPhase.paused && widget.owner.hasPendingLogin;
    final canLogin =
        !_restoring &&
        !inProgress &&
        {
          SyncAuthPhase.disabled,
          SyncAuthPhase.loginRequired,
          SyncAuthPhase.revoked,
          SyncAuthPhase.error,
        }.contains(view.phase);
    final enabled = canLogin && !_busy;
    final origin = _loginOrigin;
    if (origin == null) {
      return const DeckFormSection(
        title: 'Аккаунт',
        children: [
          DeckNotice(
            message: 'Не удалось прочитать адрес связанного сервиса. Вход заблокирован. Локальные данные сохранены.',
            tone: DeckTone.error,
          ),
        ],
      );
    }
    final message = _restoring
        ? 'Проверяем состояние аккаунта…'
        : switch (view.phase) {
            SyncAuthPhase.disabled => 'Синхронизация выключена. Локальные серверы доступны без аккаунта.',
            SyncAuthPhase.starting => 'Открываем вход через браузер…',
            SyncAuthPhase.awaitingApproval =>
              view.userCode == null
                  ? 'Завершите вход через VK ID. Вы вернётесь в ServerDeck автоматически.'
                  : 'Подтвердите подключение этого устройства в браузере.',
            SyncAuthPhase.protecting => 'Сохраняем защищённый вход…',
            SyncAuthPhase.signedIn => 'Вход выполнен.',
            SyncAuthPhase.disconnectRequired => 'Выход не завершён. Локальные данные сохранены. Завершите выход в разделе «Устройства».',
            SyncAuthPhase.loginRequired =>
              view.errorCode == null
                  ? 'Для синхронизации нужен вход.'
                  : _authError(view.errorCode),
            SyncAuthPhase.revoked => 'Доступ устройства отозван. Локальные SSH-данные сохранены; при компрометации замените их на серверах.',
            SyncAuthPhase.vaultReset => 'Хранилище сброшено. Для синхронизации подключитесь к новому хранилищу в разделе «Устройства». Локальные данные сохранены.',
            SyncAuthPhase.paused =>
              widget.owner.hasPendingLogin
                  ? 'Вход приостановлен. Продолжим после возврата из браузера.'
                  : 'Синхронизация приостановлена.',
            SyncAuthPhase.error => _authError(view.errorCode),
          };
    return DeckFormSection(
      title: 'Аккаунт',
      children: [
        DeckStatus(
          label: message,
          tone: view.phase == SyncAuthPhase.signedIn
              ? DeckTone.neutral
              : {
                  SyncAuthPhase.revoked,
                  SyncAuthPhase.vaultReset,
                  SyncAuthPhase.error,
                }.contains(view.phase)
              ? DeckTone.warning
              : DeckTone.neutral,
        ),
        if (!_restoring && view.phase == SyncAuthPhase.signedIn)
          _SyncSummary(owner: widget.owner),
        if (_error != null) DeckNotice(message: _error!, tone: DeckTone.error),
        if (view.phase == SyncAuthPhase.signedIn)
          StreamBuilder<SyncVaultView>(
            stream: widget.owner.vault.changes,
            builder: (_, _) =>
                widget.owner.vault.view.phase == SyncVaultPhase.ready
                ? const SizedBox.shrink()
                : SyncRecoveryView(
                    owner: widget.owner.vault,
                    platform: widget.platform,
                  ),
          ),
        if (view.accountId != null || view.deviceId != null)
          DeckExpander(
            key: ValueKey((widget.owner, view.accountId, view.deviceId)),
            tilePadding: EdgeInsets.zero,
            title: const Text('Идентификаторы'),
            children: [
              if (view.accountId != null)
                DeckKeyValue(
                  label: 'Аккаунт',
                  value: view.accountId!,
                  selectable: true,
                ),
              if (view.deviceId != null)
                DeckKeyValue(
                  label: 'Это устройство',
                  value: view.deviceId!,
                  selectable: true,
                ),
            ],
          ),
        if (widget.owner.lifecycle != null &&
            view.phase == SyncAuthPhase.signedIn)
          const Text('Выход и смена аккаунта доступны в разделе «Устройства».'),
        if (canLogin || inProgress) ...[
          DeckTextField(
            key: const ValueKey('sync-device-name'),
            label: 'Имя этого устройства',
            controller: _name,
            enabled: enabled,
            error: _name.text.isNotEmpty && !_validName
                ? 'Введите имя до 100 символов без управляющих знаков.'
                : null,
            onChanged: (_) => setState(() => _error = null),
          ),
          DeckKeyValue(label: 'Сервис для входа', value: origin.value),
          Text(
            widget.platform == 'android'
                ? 'Профили SSH, пароли, приватные ключи, карточки ПО, группы и теги шифруются. Ключ хранилища, парольная фраза и доверие к ключам остаются на устройстве.'
                : 'Будут синхронизироваться SSH-профили, пароли, приватные ключи, карточки ПО, группы и теги в зашифрованном виде. Ключ хранилища, passphrase и доверие к SSH-ключам не передаются.',
          ),
          if (widget.platform == 'android')
            PrivacyPolicyLink(
              key: ValueKey(origin.value),
              owner: widget.owner,
              origin: origin.value,
            ),
          if (view.userCode != null)
            DeckKeyValue(
              label: 'Код подключения',
              value: view.userCode!,
              selectable: true,
            ),
          if (view.userCode != null)
            Text(
              widget.platform == 'android'
                  ? 'Сверьте код, имя и платформу в браузере. Вход не заменит данные.'
                  : 'Сверьте код, имя и платформу устройства в браузере. Вход сам по себе не разрешает заменять ваши данные.',
            ),
          DeckActions(
            children: [
              if (canLogin)
                DeckButton(
                  key: const ValueKey('sync-login'),
                  kind: DeckButtonKind.primary,
                  onPressed:
                      enabled &&
                          _validName &&
                          {'windows', 'android'}.contains(widget.platform)
                      ? _login
                      : null,
                  pending: _busy,
                  child: Text(
                    widget.platform == 'android'
                        ? 'Войти через VK ID'
                        : 'Войти через браузер для синхронизации',
                  ),
                ),
              if (inProgress)
                DeckButton(
                  key: const ValueKey('sync-cancel-login'),
                  onPressed: _cancel,
                  child: const Text('Отменить вход'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SyncSummary extends StatelessWidget {
  const _SyncSummary({required this.owner});
  final SyncOwner owner;

  @override
  Widget build(BuildContext context) => StreamBuilder<SyncVaultView>(
    stream: owner.vault.changes,
    builder: (_, _) => StreamBuilder<SyncCycleView>(
      stream: owner.cycle?.changes,
      builder: (_, _) {
        final vault = owner.vault.view.phase;
        final phase = owner.cycle?.view.phase;
        final label = switch (vault) {
          SyncVaultPhase.locked => 'Для синхронизации разблокируйте хранилище ключом с другого устройства.',
          SyncVaultPhase.error =>
            'Проверьте ошибку хранилища перед синхронизацией.',
          SyncVaultPhase.checking ||
          SyncVaultPhase.unlocking => 'Подготавливаем хранилище…',
          SyncVaultPhase.unavailable => 'Хранилище пока недоступно.',
          SyncVaultPhase.ready => switch (phase) {
            SyncCyclePhase.conflict =>
              'Конфликт данных. Выберите набор в разделе «Синхронизация».',
            SyncCyclePhase.consent =>
              'Подтвердите обмен в разделе «Синхронизация».',
            SyncCyclePhase.offlinePending =>
              'Ожидается отправка изменений или повторная сверка.',
            SyncCyclePhase.synced => 'Синхронизация завершена.',
            SyncCyclePhase.error => 'Синхронизация остановлена. Проверьте причину в разделе «Синхронизация».',
            SyncCyclePhase.paused => 'Синхронизация на паузе.',
            SyncCyclePhase.checking => 'Идёт сверка данных.',
            SyncCyclePhase.publishing => 'Идёт отправка данных.',
            SyncCyclePhase.waitingForKey =>
              'Синхронизация ожидает ключ хранилища.',
            null => 'Синхронизация пока недоступна.',
          },
        };
        return DeckStatus(
          label: label,
          tone: vault == SyncVaultPhase.ready && phase == SyncCyclePhase.synced
              ? DeckTone.success
              : DeckTone.neutral,
        );
      },
    ),
  );
}

String _cycleError(String? code) => switch (code) {
  'INVALID_ARGUMENT' =>
    'Неверный формат данных или повреждены связи. Локальные данные сохранены.',
  'NETWORK_ERROR' || 'TIMEOUT' =>
    'Сервис недоступен. Локальные данные и ожидающие изменения сохранены.',
  'CONTENT_UPDATE_REQUIRED' || 'unsupported_content_version' => 'Обновите приложение, чтобы прочитать эту версию данных. Сбрасывать хранилище не нужно.',
  'RESOURCE_EXHAUSTED' ||
  'resource_exhausted' ||
  'STORAGE_UNAVAILABLE' ||
  'storage_unavailable' => 'Не хватает места или хранилище недоступно. Освободите место и повторите синхронизацию.',
  'PROTECTION_UNAVAILABLE' => 'Локальная защита недоступна. Данные сохранены.',
  'CONFLICT' ||
  'revision_changed' ||
  'revision_conflict' ||
  'RECONCILIATION_REQUIRED' =>
    'Данные изменились. Нужна свежая сверка перед применением.',
  'rate_limited' || 'storage_busy' => 'Сервис просит подождать перед повтором.',
  'AUTH_REQUIRED' ||
  'unauthenticated' ||
  'token_expired' => 'Для синхронизации нужен повторный вход.',
  'device_revoked' => 'Доступ устройства отозван. Локальные данные сохранены.',
  'vault_reset' => 'Хранилище сброшено. Подключите новое хранилище, сохранив локальные данные.',
  'CONSENT_CANCELLED' => 'Выбор отменён. Обе версии сохранены.',
  _ => 'Синхронизация не завершена. Сохранённые данные доступны локально.',
};
String _lastSuccess(int? value) {
  if (value == null) return 'Успешной синхронизации ещё не было';
  try {
    final d = DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} ${two(d.hour)}:${two(d.minute)}';
  } catch (_) {
    return 'Время недоступно';
  }
}

String _bytes(int? value) {
  if (value == null) return 'Будет известен после подготовки изменений';
  if (value < 1024) return '$value Б';
  if (value < 1024 * 1024) return '${(value / 1024).toStringAsFixed(1)} КиБ';
  if (value < 1024 * 1024 * 1024)
    return '${(value / (1024 * 1024)).toStringAsFixed(1)} МиБ';
  return '${(value / (1024 * 1024 * 1024)).toStringAsFixed(1)} ГиБ';
}

String _counts(SyncMergeCounts c) =>
    'Серверов: ${c.profiles}, карточек ПО: ${c.cards}. '
    'Групп: ${c.groups}, тегов: ${c.tags}, серверов с назначениями: ${c.members}';
String _delta(SyncMergeChanges c) =>
    'Серверы: добавить ${c.added.profiles}, изменить ${c.changed.profiles}, удалить ${c.removed.profiles}.\n'
    'Карточки ПО: добавить ${c.added.cards}, изменить ${c.changed.cards}, удалить ${c.removed.cards}.\n'
    'Группы: добавить ${c.added.groups}, изменить ${c.changed.groups}, удалить ${c.removed.groups}.\n'
    'Теги: добавить ${c.added.tags}, изменить ${c.changed.tags}, удалить ${c.removed.tags}.\n'
    'Назначения: добавить ${c.added.members}, изменить ${c.changed.members}, удалить ${c.removed.members}.';
String _conflictReason(SyncMergeConflictKind kind) => switch (kind) {
  SyncMergeConflictKind.firstDifferentId =>
    'Разные версии одной записи при подключении',
  SyncMergeConflictKind.concurrentCreate => 'Одна запись создана по-разному',
  SyncMergeConflictKind.editEdit => 'Запись изменена с обеих сторон',
  SyncMergeConflictKind.deleteEdit =>
    'Запись удалена с одной стороны и изменена с другой',
  SyncMergeConflictKind.catalog => 'Каталог изменён с обеих сторон',
  SyncMergeConflictKind.missingProfile =>
    'У карточки или назначения отсутствует связанный сервер',
  SyncMergeConflictKind.duplicateCredential =>
    'Повторная связь с учётными данными',
  SyncMergeConflictKind.duplicateReference => 'Повторная связь с объектом',
  SyncMergeConflictKind.limits => 'Объединённый набор превышает лимит',
};

/// C07/C10/C11/C18/C24/C25 functional status and whole-set confirmation.
/// It consumes only the owner's vetted projection and never reads domain records.
class SyncStatusView extends StatefulWidget {
  const SyncStatusView({super.key, required this.owner});
  final SyncCycleActions owner;
  @override
  State<SyncStatusView> createState() => _SyncStatusViewState();
}

class _SyncStatusViewState extends State<SyncStatusView> {
  StreamSubscription<SyncCycleView>? _subscription;
  SyncMergePreview? _preview;
  SyncMergeChoice? _choice;
  bool _confirmed = false, _busy = false, _stale = false;
  int _generation = 0, _visibleConflicts = 20;
  String? _error;
  @override
  void initState() {
    super.initState();
    _bind();
  }

  void _bind() {
    _generation++;
    _busy = false;
    _error = null;
    _syncPreview();
    final owner = widget.owner;
    _subscription = owner.changes.listen((_) {
      if (!mounted || owner != widget.owner) return;
      setState(() {
        _syncPreview();
        _error = null;
      });
    });
  }

  void _syncPreview() {
    final preview = widget.owner.view.preview;
    if (identical(_preview, preview)) return;
    _preview = preview;
    _confirmed = false;
    _stale = false;
    _visibleConflicts = 20;
    _choice = preview?.merged != null ? SyncMergeChoice.automatic : null;
  }

  @override
  void didUpdateWidget(SyncStatusView old) {
    super.didUpdateWidget(old);
    if (old.owner != widget.owner) {
      unawaited(_subscription?.cancel());
      _preview = null;
      _bind();
    }
  }

  @override
  void dispose() {
    _generation++;
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  Future<void> _invoke(Future<void> Function(SyncCycleActions) action) async {
    if (_busy) return;
    final owner = widget.owner, generation = _generation, preview = _preview;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(owner);
    } catch (error) {
      if (mounted &&
          owner == widget.owner &&
          generation == _generation &&
          identical(preview, owner.view.preview))
        setState(() {
          _confirmed = false;
          _stale =
              error is OperationFailure && error.code == FailureCode.conflict;
          _error = _stale
              ? 'Данные изменились. Обновите сведения и подтвердите заново.'
              : 'Не удалось выполнить действие. Проверьте состояние синхронизации и повторите попытку.';
        });
    } finally {
      if (mounted && owner == widget.owner && generation == _generation)
        setState(() => _busy = false);
    }
  }

  Future<void> _submit(SyncMergePreview shown) async {
    final preview = _preview, choice = _choice;
    if (_stale ||
        !identical(shown, preview) ||
        (shown.conflicts.isNotEmpty && !_confirmed) ||
        preview == null ||
        choice == null ||
        !identical(preview, widget.owner.view.preview))
      return;
    await _invoke((owner) => owner.confirm(preview, choice));
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.owner.view;
    final message = switch (view.phase) {
      SyncCyclePhase.paused => 'Синхронизация приостановлена.',
      SyncCyclePhase.waitingForKey =>
        'Для синхронизации нужно разблокировать хранилище.',
      SyncCyclePhase.checking => 'Сверяем данные между устройством и сервисом…',
      SyncCyclePhase.consent => 'Синхронизация ожидает подтверждения.',
      SyncCyclePhase.conflict =>
        'Обнаружен конфликт. Выберите целый согласованный набор.',
      SyncCyclePhase.publishing => 'Передаём зашифрованные изменения…',
      SyncCyclePhase.synced => 'Данные подтверждены устройством и сервисом.',
      SyncCyclePhase.offlinePending =>
        'Есть ожидающие изменения или нужна повторная сверка.',
      SyncCyclePhase.error => 'Синхронизация требует внимания.',
    };
    final actionable =
        !_busy &&
        !{
          SyncCyclePhase.paused,
          SyncCyclePhase.waitingForKey,
          SyncCyclePhase.checking,
          SyncCyclePhase.publishing,
        }.contains(view.phase);
    final chooseEnabled = actionable && !_stale;
    final preview = _preview;
    final target = preview == null
        ? null
        : switch (_choice) {
            SyncMergeChoice.automatic => preview.merged,
            SyncMergeChoice.local => preview.local,
            SyncMergeChoice.server => preview.server,
            null => null,
          };
    final changes = preview == null
        ? null
        : switch (_choice) {
            SyncMergeChoice.automatic => preview.automaticChanges,
            SyncMergeChoice.server => preview.serverChanges,
            _ => null,
          };
    final serviceChanges = switch (_choice) {
      SyncMergeChoice.local => preview?.localToService,
      SyncMergeChoice.automatic => preview?.automaticOnService,
      _ => null,
    };
    final legacy = target?.legacyMetadataOnlyKeys ?? 0;
    final simple = preview != null && preview.conflicts.isEmpty;
    final first = simple && preview.remoteRevision == 0;
    final cancel = DeckButton(
      key: const ValueKey('sync-merge-cancel'),
      onPressed: actionable
          ? () {
              widget.owner.cancelPreview();
              setState(() {
                _confirmed = false;
                _error = null;
              });
            }
          : null,
      child: Text(simple ? 'Отмена' : 'Отменить выбор'),
    );
    final warnings = <Widget>[
      if (_choice != null && preview?.upgradesCatalog(_choice!) == true)
        const DeckNotice(
          message: 'Обновите ServerDeck на остальных устройствах. Старые версии не смогут синхронизировать этот набор.',
          tone: DeckTone.warning,
        ),
      if (preview?.baseUnavailable == true)
        const DeckNotice(
          message: 'Исходная общая версия недоступна. При объединении могут вернуться удалённые записи. Проверьте новый состав данных целиком перед согласованием.',
          tone: DeckTone.warning,
        ),
      if (legacy > 0)
        DeckNotice(
          message:
              'Ключей со старым зашифрованным форматом: $legacy. При переносе проверена только открытая метаинформация; окончательная проверка будет при локальном вводе passphrase.',
          tone: DeckTone.warning,
        ),
      const Text(
        'Значения паролей и приватных ключей не показываются. Доверие к SSH-ключам проверяется отдельно на каждом устройстве.',
      ),
    ];
    return DeckFormSection(
      title: 'Состояние синхронизации',
      children: [
        DeckStatus(
          label: message,
          tone: view.phase == SyncCyclePhase.synced
              ? DeckTone.success
              : {
                  SyncCyclePhase.error,
                  SyncCyclePhase.conflict,
                }.contains(view.phase)
              ? DeckTone.warning
              : DeckTone.neutral,
        ),
        DeckKeyValue(
          label: 'Локальные правки без подтверждения',
          value: '${view.pendingChanges}',
        ),
        DeckKeyValue(
          label: 'Размер подготовленного зашифрованного набора',
          value: _bytes(view.pendingBytes),
        ),
        DeckKeyValue(
          label: 'Последний успех',
          value: _lastSuccess(view.lastSuccessUtc),
        ),
        if (view.errorCode != null)
          DeckNotice(
            message: _cycleError(view.errorCode),
            tone: view.phase == SyncCyclePhase.error
                ? DeckTone.error
                : DeckTone.warning,
          ),
        if (view.retryAfterSeconds != null)
          Text(
            'Следующий повтор не раньше чем через ${view.retryAfterSeconds} с.',
          ),
        if (_error != null) DeckNotice(message: _error!, tone: DeckTone.error),
        if (!simple || _stale)
          DeckButton(
            key: const ValueKey('sync-retry'),
            onPressed: actionable
                ? () => _invoke((owner) => owner.retry())
                : null,
            pending: _busy,
            child: Text(
              preview == null
                  ? 'Повторить синхронизацию'
                  : simple
                  ? 'Обновить сведения'
                  : 'Обновить план',
            ),
          ),
        if (simple) ...[
          Text(first ? 'Первая синхронизация' : 'Синхронизация с облаком'),
          if (first) ...[
            Text(
              preview.local.isEmpty
                  ? 'На устройстве и в облаке пока нет данных. Новые записи будут синхронизироваться автоматически.'
                  : 'Облачное хранилище пусто. В него будут загружены в зашифрованном виде профили SSH с данными для подключения, карточки ПО, группы и теги.',
            ),
            const Text('Локальные данные останутся без изменений.'),
          ] else ...[
            const Text(
              'Совместимые данные будут объединены. Профили SSH с данными для подключения, карточки ПО, группы и теги передаются в зашифрованном виде.',
            ),
          ],
          DeckKeyValue(
            label: 'На этом устройстве',
            value: _counts(preview.local),
          ),
          DeckKeyValue(label: 'В сервисе', value: _counts(preview.server)),
          if (changes != null)
            DeckKeyValue(
              label: 'Изменения на устройстве',
              value: _delta(changes),
            ),
          if (serviceChanges != null)
            DeckKeyValue(
              label: 'Изменения в сервисе',
              value: _delta(serviceChanges),
            ),
          if (target != null)
            DeckKeyValue(label: 'После синхронизации', value: _counts(target)),
          ...warnings,
          DeckActions(
            children: [
              DeckButton(
                key: const ValueKey('sync-merge-confirm'),
                kind: DeckButtonKind.primary,
                onPressed: chooseEnabled && target != null
                    ? () => _submit(preview)
                    : null,
                pending: _busy,
                child: Text(
                  preview.baseUnavailable ||
                          !preview.requiresConsent ||
                          preview.upgradesCatalog(SyncMergeChoice.automatic)
                      ? 'Подтвердить синхронизацию'
                      : 'Включить синхронизацию',
                ),
              ),
              cancel,
            ],
          ),
        ] else if (preview != null)
          DeckPlanSummary.content(
            children: [
              DeckKeyValue(
                label: 'На этом устройстве',
                value: _counts(preview.local),
              ),
              DeckKeyValue(label: 'В сервисе', value: _counts(preview.server)),
              if (preview.conflicts.isNotEmpty) ...[
                Text('Причин конфликта: ${preview.conflicts.length}'),
                for (final conflict in preview.conflicts.take(
                  _visibleConflicts,
                ))
                  DeckListItem(
                    title: _conflictReason(conflict.reason),
                    description: conflict.id == null
                        ? null
                        : '${conflict.kind == 'software' ? 'Карточка ПО' : 'Сервер'}: ${conflict.id}',
                  ),
                if (_visibleConflicts < preview.conflicts.length)
                  DeckLoadMore(
                    hasMore: true,
                    onLoad: () => setState(() => _visibleConflicts += 20),
                  ),
              ],
              DropdownButtonFormField<SyncMergeChoice>(
                key: ObjectKey(preview),
                initialValue: _choice,
                decoration: const InputDecoration(
                  labelText: 'Какой набор использовать',
                ),
                items: [
                  if (preview.localAvailable)
                    const DropdownMenuItem(
                      value: SyncMergeChoice.local,
                      child: Text('Устройство'),
                    ),
                  const DropdownMenuItem(
                    value: SyncMergeChoice.server,
                    child: Text('Облако'),
                  ),
                ],
                onChanged: chooseEnabled
                    ? (value) => setState(() {
                        _choice = value;
                        _confirmed = false;
                      })
                    : null,
              ),
              if (_choice == SyncMergeChoice.local)
                DeckNotice(
                  message:
                      'Набор сервиса будет заменён локальным целиком. Не войдёт из сервиса: ${_counts(preview.serverChanges.added)}. Локальные данные останутся.',
                  tone: DeckTone.warning,
                ),
              if (_choice == SyncMergeChoice.server)
                const DeckNotice(
                  message: 'Локальный набор будет заменён набором сервиса целиком. Локальные записи, которых нет в сервисе, будут удалены.',
                  tone: DeckTone.warning,
                ),
              if (target != null)
                DeckDiff(
                  entries: [
                    DeckDifference(
                      label: 'Серверов в локальном наборе',
                      before: '${preview.local.profiles}',
                      after: '${target.profiles}',
                      change:
                          changes != null &&
                              changes.added.profiles +
                                      changes.changed.profiles +
                                      changes.removed.profiles >
                                  0
                          ? DeckChange.changed
                          : DeckChange.unchanged,
                    ),
                    DeckDifference(
                      label: 'Карточек ПО в локальном наборе',
                      before: '${preview.local.cards}',
                      after: '${target.cards}',
                      change:
                          changes != null &&
                              changes.added.cards +
                                      changes.changed.cards +
                                      changes.removed.cards >
                                  0
                          ? DeckChange.changed
                          : DeckChange.unchanged,
                    ),
                  ],
                ),
              ...warnings,
              if (target != null) ...[
                DeckKeyValue(
                  label: 'После синхронизации',
                  value: _counts(target),
                ),
                Text(switch (_choice!) {
                  SyncMergeChoice.server =>
                    'Заменить данные устройства набором сервиса целиком',
                  SyncMergeChoice.local =>
                    'Заменить данные сервиса набором устройства целиком',
                  SyncMergeChoice.automatic =>
                    'Объединить данные устройства и сервиса',
                }),
                if (changes != null ||
                    preview.local.hasCatalog ||
                    preview.server.hasCatalog)
                  DeckKeyValue(
                    label: 'Изменения на устройстве',
                    value: _delta(changes ?? SyncMergeChanges.none),
                  ),
                if (serviceChanges != null ||
                    preview.local.hasCatalog ||
                    preview.server.hasCatalog)
                  DeckKeyValue(
                    label: 'Изменения в сервисе',
                    value: _delta(serviceChanges ?? SyncMergeChanges.none),
                  ),
              ],
              CheckboxListTile(
                key: const ValueKey('sync-merge-consent'),
                value: _confirmed,
                onChanged: chooseEnabled && target != null
                    ? (value) => setState(() => _confirmed = value ?? false)
                    : null,
                title: const Text(
                  'Я проверил план и согласен применить выбранный набор',
                ),
              ),
              DeckActions(
                children: [
                  DeckButton(
                    key: const ValueKey('sync-merge-confirm'),
                    kind: DeckButtonKind.primary,
                    onPressed: chooseEnabled && _confirmed && target != null
                        ? () => _submit(preview)
                        : null,
                    pending: _busy,
                    child: const Text('Применить выбранный набор'),
                  ),
                  cancel,
                ],
              ),
            ],
          ),
      ],
    );
  }
}
