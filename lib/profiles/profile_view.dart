import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide ConnectionState;

import '../domain/models.dart';
import '../files/files_owner.dart';
import '../files/files_view.dart';
import '../files/sftp_port.dart';
import '../console/console_owner.dart';
import '../operations/operation_owner.dart';
import '../operations/operation_view.dart';
import '../console/console_view.dart';
import '../software/software_owner.dart';
import '../software/software_view.dart';
import '../journals/journal_owner.dart';
import '../journals/journal_view.dart';
import '../shell/foundation_shell.dart';
import '../theme/brand_assets.dart';
import '../theme/brand_theme.dart';
import '../domain/error_presentation.dart';
import '../ui/deck_components.dart';
import '../monitoring/monitoring_owner.dart';
import '../monitoring/monitoring_view.dart';
import 'profile_controller.dart';
import 'catalog.dart';
import 'catalog_commands.dart';
import '../runtime/update_activity.dart';
import '../monitoring/monitoring_models.dart';
import '../monitoring/monitoring_history.dart';
import '../monitoring/network_traffic.dart';

import 'overview_events.dart';

import 'profile_form.dart';
import '../runtime/platform_ports.dart';

part 'overview.dart';
part 'mobile_overview.dart';
part 'catalog_view.dart';

class ProfileViewPanel extends StatefulWidget {
  const ProfileViewPanel({
    super.key,
    required this.controller,
    required this.pickKey,
    this.monitoring,
    this.journals,
    this.consoles,
    this.commands,
    this.onRevokeOperationGrant,
    this.software,
    this.files,
    this.onApplicationSettings,
    this.onImport,
    this.applicationStatus,
    this.runtimeNotice,
    this.capabilities = PlatformCapabilities.windows,
  });
  final ProfileController controller;
  final PlatformCapabilities capabilities;
  final MonitoringOwner? monitoring;
  final JournalsOwner? journals;
  final ConsoleOwner? consoles;
  final OperationOwner? commands;
  final RevokeOperationGrant? onRevokeOperationGrant;
  final SoftwareOwner? software;
  final FilesOwner? files;
  final Future<void> Function()? onApplicationSettings;
  final Future<void> Function()? onImport;
  final Widget? applicationStatus, runtimeNotice;
  final Future<Uint8List?> Function() pickKey;
  @override
  State<ProfileViewPanel> createState() => _ProfileViewPanelState();
}

enum _ServerSection {
  software('ПО', Icons.apps_outlined),
  files('Файлы', Icons.folder_outlined),
  journals('Журналы', Icons.description_outlined),
  monitoring('Мониторинг', Icons.monitor_outlined),
  console('Консоль', Icons.terminal),
  operations('Операции', Icons.history),
  settings('Настройки', Icons.tune);

  const _ServerSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum _ProfileAction { edit, delete }

const _manualLogin = 'Для автоматического подключения войдите вручную';

class _ProfileViewPanelState extends State<ProfileViewPanel>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  _OverviewState _overview = _OverviewState();
  _EventTarget? _event;
  int _catalogEpoch = 0;
  bool _workspaceOpen = false, _onboarding = false, _promptOpen = false;
  String? _workspaceProfileId;
  _VerificationLease? _verification;
  final _ownedRoutes =
      <Route<dynamic>, ({NavigatorState navigator, bool catalog})>{};
  _ServerSection _section = _ServerSection.software;
  String? _returnCard;
  bool _askingToLeaveFiles = false;
  bool get _hasFiles =>
      widget.capabilities.supportsFiles && widget.files != null;
  (String, int, String)? _journalIntent;
  List<_ServerSection> get _visibleSections => [
    _ServerSection.software,
    if (_hasFiles) _ServerSection.files,
    if (widget.capabilities.supportsJournals) _ServerSection.journals,
    if (widget.capabilities.supportsMonitoring) _ServerSection.monitoring,
    if (widget.capabilities.supportsConsole) _ServerSection.console,
    if (widget.capabilities.supportsMcp &&
        widget.commands != null &&
        widget.onRevokeOperationGrant != null)
      _ServerSection.operations,
    _ServerSection.settings,
  ];
  final _shownPrompts = <String>{};
  int _navigationGeneration = 0;
  // Background monitoring must never imply foreground authorization.
  final _interactive = ValueNotifier<bool>(
    WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
  );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _interactive.value = state == AppLifecycleState.resumed;
    if (_mobile && _interactive.value) {
      // Pending challenges may have arrived without a frame while hidden.
      _changed();
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _search.text = widget.controller.query;
    _catalogEpoch = widget.controller.catalogEpoch;
    widget.controller.addListener(_changed);
    unawaited(widget.controller.refresh());
  }

  ProfileView? _editingProfile;
  Future<void> _edit([ProfileView? profile]) async {
    if (profile == null && !widget.controller.canCreate) return;
    if (_mobile) _editingProfile = profile;
    final controller = widget.controller;
    final navigation = _navigationGeneration;
    late final ProfileSaveOutcome? saved;
    try {
      saved = await _showOwnedDialog<ProfileSaveOutcome>(
        barrierDismissible: false,
        builder: (_) => ProfileForm(
          controller: controller,
          pickKey: widget.pickKey,
          profile: profile,
          onSavingChanged: _mobile && profile != null
              ? (saving) {
                  if (!mounted || navigation != _navigationGeneration) return;
                  // The refreshed list can expose our own revision before update
                  // returns the save outcome. Always recheck a retained editor.
                  _editingProfile = saving ? null : profile;
                  if (!saving) _changed();
                }
              : null,
          confirmDiscard: _mobile
              ? () => _confirm(
                  'Выйти без сохранения?',
                  const Text('Изменения профиля будут потеряны.'),
                  'Выйти без сохранения',
                  cancelLabel: 'Продолжить ввод',
                )
              : null,
        ),
      );
    } finally {
      if (identical(_editingProfile, profile)) _editingProfile = null;
    }
    if (!mounted ||
        saved == null ||
        controller != widget.controller ||
        navigation != _navigationGeneration)
      return;
    await controller.refresh();
    if (!mounted ||
        controller != widget.controller ||
        navigation != _navigationGeneration)
      return;
    await _selectServer(saved.profileId, verify: saved.requiresConnection);
  }

  @override
  void didUpdateWidget(covariant ProfileViewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.files != widget.files ||
        oldWidget.controller != widget.controller) {
      oldWidget.files?.leave();
      _returnCard = null;
      if (_section == _ServerSection.files) _section = _ServerSection.software;
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.journals != widget.journals) {
      _overview = _OverviewState();
      _event = null;
    }
    if (oldWidget.controller != widget.controller) {
      _search.text = widget.controller.query;
      _catalogEpoch = widget.controller.catalogEpoch;
      _navigationGeneration++;
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _onboarding = false;
      _removeOwnedDialogs();
      _verification?.close(current: oldWidget.controller.details?.connection);
      _verification = null;
      _changed();
    }
  }

  Future<T?> _showOwnedDialog<T>({
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    bool catalog = false,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
    );
    _ownedRoutes[route] = (navigator: navigator, catalog: catalog);
    try {
      return await navigator.push<T>(route);
    } finally {
      _ownedRoutes.remove(route);
    }
  }

  void _removeOwnedDialogs({bool catalogOnly = false}) {
    final routes = {
      for (final entry in _ownedRoutes.entries)
        if (!catalogOnly || entry.value.catalog)
          entry.key: entry.value.navigator,
    };
    if (routes.isEmpty) return;
    for (final route in routes.keys) {
      _ownedRoutes.remove(route);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final entry in routes.entries) {
        if (entry.value.mounted && entry.key.isActive)
          entry.value.removeRoute(entry.key);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _retireWorkspace() {
    if (_section == _ServerSection.files) {
      widget.files?.leave();
      _section = _ServerSection.software;
    }
    _returnCard = null;
    _event = null;
    _journalIntent = null;
    _navigationGeneration++;
    _onboarding = false;
    _verification?.close(
      current:
          widget.controller.details?.profile.profileId == _workspaceProfileId
          ? widget.controller.details?.connection
          : null,
    );
    _verification = null;
    _removeOwnedDialogs();
    _shownPrompts.clear();
  }

  void _changed() {
    if (!mounted) return;
    final controller = widget.controller;
    if (_search.text != controller.query) _search.text = controller.query;
    if (_catalogEpoch != controller.catalogEpoch) {
      _catalogEpoch = controller.catalogEpoch;
      _removeOwnedDialogs(catalogOnly: true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = widget.controller;
      if (_workspaceOpen &&
          (c.selected != _workspaceProfileId ||
              !c.items.any((p) => p.profileId == _workspaceProfileId))) {
        _retireWorkspace();
        _workspaceProfileId = c.selected;
        _workspaceOpen = c.selected != null;
      }
      final editing = _editingProfile;
      if (editing != null &&
          (c.items.any(
                (p) =>
                    p.profileId == editing.profileId &&
                    p.connectionRevision != editing.connectionRevision,
              ) ||
              (c.details?.profile.profileId == editing.profileId &&
                  c.details!.profile.connectionRevision !=
                      editing.connectionRevision))) {
        _editingProfile = null;
        _removeOwnedDialogs();
      }
      _offerPrompt();
    });
  }

  ({String id, String token, bool home})? _mobilePrompt;

  String _token(String id, String attempt, String nonce) =>
      '$id:$attempt:$nonce';

  void _offerPrompt() {
    final c = widget.controller, d = c.details;
    final mobile = _mobile && widget.monitoring != null;
    if (_mobile && !_interactive.value) return;
    if (mobile && widget.monitoring?.active != true) return;
    if (_promptOpen || c.pending || _ownedRoutes.isNotEmpty) return;
    if (mobile) {
      final route = ModalRoute.of(context);
      if (route?.isCurrent != true || route!.willHandlePopInternally) return;
    }
    if (mobile && c.selected == null) {
      for (final p in c.items) {
        final status = c.connections[p.profileId];
        if (status == null) continue;
        // The connection projection includes the current challenge. The
        // trust map may still contain an older observation after a read error.
        if (_promptFor(p, status, status.challenge, home: true)) return;
      }
      return;
    }
    if ((!_onboarding && !mobile) ||
        d == null ||
        d.profile.profileId != _workspaceProfileId)
      return;
    final connection = d.connection;
    final challenge = d.trust.challenge ?? connection.challenge;
    if (challenge == null &&
        (connection.state == ConnectionState.connected ||
            connection.state == ConnectionState.failed ||
            connection.state == ConnectionState.cancelled)) {
      _onboarding = false;
      return;
    }
    _promptFor(d.profile, connection, challenge);
  }

  bool _promptFor(
    ProfileView p,
    ConnectionView connection,
    TrustChallenge? challenge, {
    bool home = false,
  }) {
    final phrase = connection.pendingInput;
    if (home && challenge != null && challenge.profileRevision != p.revision) {
      return false;
    }
    if ((home || !_onboarding) && challenge?.kind != TrustKind.first) {
      // A retained-key warning does not replace the login's passphrase.
      challenge = null;
    }
    final token = challenge != null
        ? _token(p.profileId, challenge.attemptId, challenge.nonce)
        : phrase != null
        ? _token(p.profileId, phrase.attemptId, phrase.nonce)
        : null;
    if (token == null || !_shownPrompts.add(token)) return false;
    if (_shownPrompts.length > 64) _shownPrompts.remove(_shownPrompts.first);
    if (_mobile) _mobilePrompt = (id: p.profileId, token: token, home: home);
    if (challenge != null) {
      unawaited(_trust(p, challenge, home: home));
    } else {
      unawaited(_phrase(p.profileId, phrase!, home: home));
    }
    return true;
  }

  bool _currentPrompt(String id, bool home) {
    if (_mobile && (!_interactive.value || widget.monitoring?.active == false))
      return false;
    if (home)
      return widget.controller.selected == null &&
          widget.controller.items.any((p) => p.profileId == id);
    return _workspaceOpen &&
        _workspaceProfileId == id &&
        widget.controller.details?.profile.profileId == id;
  }

  Future<void> _verifySaved(String id) async {
    final c = widget.controller;
    if (!mounted || !_workspaceOpen || id != _workspaceProfileId) return;
    _verification?.close(current: c.details?.connection);
    final lease = _VerificationLease(c, id);
    _verification = lease;
    await c.select(id);
    final d = c.details;
    if (lease.closed ||
        !mounted ||
        !_workspaceOpen ||
        d?.profile.profileId != id)
      return;
    if (d!.connection.state != ConnectionState.connected) {
      await c.connect(d.profile, onStarted: lease.admit);
    } else if (d.trust.challenge == null && d.connection.challenge == null) {
      _onboarding = false;
    }
  }

  Future<void> _selectServer(
    String id, {
    bool verify = false,
    _ServerSection? section,
    _EventTarget? event,
  }) async {
    if (_section == _ServerSection.files && !await _allowFileExit()) return;
    _retireWorkspace();
    if (section != null) _section = section;
    _event = event;
    _workspaceOpen = true;
    _workspaceProfileId = id;
    _onboarding = verify;
    final navigation = _navigationGeneration, controller = widget.controller;
    await controller.select(id);
    if (!mounted ||
        navigation != _navigationGeneration ||
        controller != widget.controller ||
        controller.details?.profile.profileId != id)
      return;
    if (verify) await _verifySaved(id);
    _changed();
  }

  Future<void> _clearSelection() async {
    if (_section == _ServerSection.files && !await _allowFileExit()) return;
    _retireWorkspace();
    _workspaceOpen = false;
    _workspaceProfileId = null;
    await widget.controller.select(null);
  }

  Future<void> _applicationSettings() =>
      _openApplicationPage(widget.onApplicationSettings, retireWorkspace: true);

  Future<void> _openApplicationPage(
    Future<void> Function()? open, {
    bool retireWorkspace = false,
  }) async {
    if (open == null) return;
    if (_section == _ServerSection.files) {
      if (!await _allowFileExit() || !mounted) return;
      // Unlike select(), opening a separate page need not notify the panel.
      setState(_retireWorkspace);
    } else if (retireWorkspace) {
      _retireWorkspace();
    }
    await open();
  }

  Future<bool> _allowFileExit({bool preview = false}) async {
    final files = widget.files;
    if (_askingToLeaveFiles) return false;
    if (files == null || !files.needsLeaveDecision) return true;
    final generation = _navigationGeneration;
    _askingToLeaveFiles = true;
    final release = widget.controller.updateActivity?.begin(
      UpdateBlocker.dialog,
    );
    try {
      final confirm = await _confirm(
        preview ? 'Вернуться к списку файлов?' : 'Выйти из файлов?',
        const Text(
          'Операция будет отменена. Уже отправленное изменение может выполниться. В выбранном месте может остаться неполная или временная копия.',
        ),
        'Отменить и выйти',
        cancelLabel: 'Остаться',
      );
      return confirm &&
          mounted &&
          _navigationGeneration == generation &&
          files == widget.files;
    } finally {
      _askingToLeaveFiles = false;
      release?.call();
    }
  }

  Future<void> _changeSection(
    _ServerSection next, {
    ConfigLink? config,
    bool returning = false,
  }) async {
    if (next == _section) return;
    final profile = widget.controller.details?.profile;
    if (profile == null) return;
    if (_section == _ServerSection.files) {
      if (!await _allowFileExit() || !mounted) return;
      widget.files?.leave();
    }
    if (!mounted || profile.profileId != widget.controller.selected) return;
    setState(() {
      _event = null;
      _journalIntent = null;
      if (!returning) _returnCard = config?.card.softwareId;
      _section = next;
    });
    if (next == _ServerSection.files)
      await widget.files!.enter(profile, config: config);
  }

  ConfigNavigation? _configNavigation(ProfileDetails shown) {
    if (!_hasFiles) return null;
    final owner = widget.files!, profile = shown.profile;
    final generation = _navigationGeneration;
    return (
      current: () {
        if (!mounted ||
            generation != _navigationGeneration ||
            _section != _ServerSection.software ||
            owner != widget.files ||
            profile.profileId != widget.controller.selected)
          return null;
        final latest = widget.controller.details;
        if (latest == null ||
            latest.profile.profileId != profile.profileId ||
            latest.profile.revision != profile.revision ||
            latest.connection.sessionId != shown.connection.sessionId) {
          return null;
        }
        // The controller can still show the previous connection while its
        // projection refreshes. Check the live source before and after get().
        try {
          if (!owner.visible || !owner.sources.admitted()) return null;
          final sessionId = owner.sources.session(profile.profileId);
          if (sessionId != shown.connection.sessionId ||
              !owner.sources.matches(profile)) {
            return null;
          }
          // Android can revoke the pending action without replacing SSH.
          return (
            profileRevision: profile.revision,
            sessionId: sessionId,
            filesGeneration: owner.generation,
          );
        } catch (_) {
          // A failed repository read cannot authorize a different target.
          return null;
        }
      },
      open: (config) {
        if (config.card.profileId == profile.profileId) {
          unawaited(_changeSection(_ServerSection.files, config: config));
        }
      },
    );
  }

  void _filesBack() {
    final owner = widget.files!;
    if (owner.preview != null && owner.directory != null) {
      unawaited(_closeFilePreview(owner));
    } else if (_returnCard != null) {
      unawaited(_changeSection(_ServerSection.software, returning: true));
    } else {
      unawaited(_clearSelection());
    }
  }

  Future<void> _closeFilePreview(FilesOwner owner) async {
    final preview = owner.preview;
    if (await _allowFileExit(preview: true) &&
        mounted &&
        owner == widget.files &&
        identical(preview, owner.preview)) {
      owner.closePreview();
    }
  }

  Widget _watchPrompt(String? homeId, Widget Function(bool) builder) {
    if (homeId == null) {
      if (!_mobile) return builder(true);
      return ValueListenableBuilder<bool>(
        valueListenable: _interactive,
        builder: (_, enabled, _) => builder(enabled),
      );
    }
    final controller = widget.controller, monitor = widget.monitoring;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, monitor, _interactive]),
      builder: (_, _) => builder(
        mounted &&
            controller == widget.controller &&
            _interactive.value &&
            !controller.pending &&
            monitor?.active == true &&
            controller.connections[homeId] != null,
      ),
    );
  }

  Future<bool> _confirm(
    String title,
    Widget child,
    String action, {
    bool prompt = false,
    String? homeId,
    String cancelLabel = 'Отмена',
  }) async =>
      await _showOwnedDialog<bool>(
        barrierDismissible: !prompt,
        builder: (context) => _watchPrompt(
          homeId,
          (enabled) => DeckDialogLayout(
            title: title,
            child: child,
            actions: [
              DeckButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(cancelLabel),
              ),
              DeckButton(
                kind: DeckButtonKind.danger,
                onPressed: enabled ? () => Navigator.pop(context, true) : null,
                child: Text(action),
              ),
            ],
          ),
        ),
      ) ??
      false;
  Future<void> _delete(ProfileView p) async {
    final controller = widget.controller, navigation = _navigationGeneration;
    final confirmed = await _confirm(
      'Удалить профиль «${p.displayName}»?',
      Text(
        '${p.displayName}\n${p.username}@${p.host}:${p.port}\nПодключение будет закрыто. Профиль и его учётные данные будут удалены.',
      ),
      'Удалить профиль',
    );
    if (!confirmed ||
        !mounted ||
        controller != widget.controller ||
        navigation != _navigationGeneration ||
        controller.selected != p.profileId)
      return;
    await controller.delete(p, confirmed: true);
  }

  Future<void> _setClassical(ProfileView p) async {
    if (_promptOpen) return;
    final controller = widget.controller, navigation = _navigationGeneration;
    final allow = !p.allowClassicalSsh;
    _promptOpen = true;
    try {
      if (allow) {
        final confirmed = await _confirm(
          'Разрешить классический SSH?',
          Text(
            '${p.displayName} · ${p.username}@${p.host}:${p.port}\n'
            'Сервер без гибридного обмена сможет использовать классический обмен ключами. '
            'Записанный трафик может быть расшифрован будущим квантовым компьютером. '
            'Проверка ключа сервера сохраняется. Разрешение действует только для этого '
            'профиля на этом устройстве. Текущее подключение будет закрыто.',
          ),
          'Разрешить для этого профиля',
        );
        if (!confirmed) return;
      }
      if (!mounted ||
          controller != widget.controller ||
          navigation != _navigationGeneration ||
          controller.selected != p.profileId)
        return;
      await controller.update(
        p,
        ProfilePatch(allowClassicalSsh: allow),
        controller.newId(),
      );
    } finally {
      _mobilePrompt = null;
      _promptOpen = false;
      if (mounted) _changed();
    }
  }

  Future<void> _trust(
    ProfileView p,
    TrustChallenge c, {
    bool home = false,
  }) async {
    if (_promptOpen || (_mobile && !_interactive.value)) return;
    _promptOpen = true;
    final navigation = _navigationGeneration, controller = widget.controller;
    try {
      // A retain challenge is issued only after the offered key matched
      // the trusted key. Only replacement carries a separate old fingerprint.
      final saved = c.kind == TrustKind.retain
          ? c.fingerprint
          : c.oldFingerprint;
      final known = _mobile && c.confirmKnown;
      final verb = switch (c.kind) {
        TrustKind.first => known ? 'Подтвердить вход' : 'Принять ключ',
        TrustKind.replace => 'Заменить ключ',
        TrustKind.retain => 'Сохранить прежний ключ',
      };
      final confirmed = await _confirm(
        known ? 'Подтвердить вход на сервер?' : '$verb сервера SSH?',
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_mobile)
              Text('${p.displayName} · ${p.username}@${c.host}:${c.port}'),
            Text(_mobile ? c.keyType : '${c.host}:${c.port} · ${c.keyType}'),
            if (saved != null) ...[
              DeckKeyValue(
                label: 'Сохранённый отпечаток',
                value: saved,
                selectable: true,
                valueStyle: BrandTypography.log,
              ),
              DeckCopyButton(
                value: saved,
                label: 'Копировать сохранённый отпечаток',
              ),
            ],
            DeckKeyValue(
              label: 'Подтверждаемый отпечаток',
              value: c.fingerprint,
              selectable: true,
              valueStyle: BrandTypography.log,
            ),
            DeckCopyButton(
              value: c.fingerprint,
              label: 'Копировать полученный отпечаток',
            ),
            Text(
              known
                  ? 'Ключ совпадает с сохранённым. Разрешить вход для этого профиля?'
                  : 'Сверьте отпечаток с доверенным источником. Решение действует для всех профилей этого адреса.',
            ),
          ],
        ),
        verb,
        prompt: true,
        homeId: home ? p.profileId : null,
      );
      final current = controller.details;
      final challenge = home
          ? controller.connections[p.profileId]?.challenge
          : current?.trust.challenge ?? current?.connection.challenge;
      if (mounted &&
          home &&
          navigation == _navigationGeneration &&
          controller == widget.controller &&
          controller.connections[p.profileId] == null) {
        // The observation disappeared after the button was pressed.
        // Fail closed without resubmitting this nonce.
        await controller.cancelOwnedAttempt(p.profileId, c.attemptId);
        return;
      }
      if (!mounted ||
          navigation != _navigationGeneration ||
          controller != widget.controller ||
          !_currentPrompt(p.profileId, home) ||
          challenge?.nonce != c.nonce ||
          challenge?.attemptId != c.attemptId ||
          challenge?.profileRevision != c.profileRevision ||
          challenge?.trustRevision != c.trustRevision ||
          challenge?.observationRevision != c.observationRevision)
        return;
      if (confirmed)
        await widget.controller.decide(
          p.profileId,
          c,
          confirmed: true,
          mutationId: widget.controller.newId(),
        );
      else if (c.kind == TrustKind.first)
        await widget.controller.cancel(p.profileId, c.attemptId);
    } finally {
      _mobilePrompt = null;
      _promptOpen = false;
      if (mounted) _changed();
    }
  }

  Future<void> _phrase(
    String id,
    PendingInput pending, {
    bool home = false,
  }) async {
    if (_promptOpen || (_mobile && !_interactive.value)) return;
    _promptOpen = true;
    final navigation = _navigationGeneration, controller = widget.controller;
    String? phrase;
    try {
      phrase = await _showOwnedDialog<String>(
        barrierDismissible: false,
        builder: (context) {
          final p = controller.items
              .where((p) => p.profileId == id)
              .firstOrNull;
          return _watchPrompt(
            home ? id : null,
            (enabled) => _PassphraseDialog(
              enabled: enabled,
              mobile: _mobile,
              target: _mobile && p != null
                  ? '${p.username}@${p.host}:${p.port}'
                  : null,
            ),
          );
        },
      );
      final current = controller.details;
      final input = home
          ? controller.connections[id]?.pendingInput
          : current?.connection.pendingInput;
      if (mounted &&
          home &&
          navigation == _navigationGeneration &&
          controller == widget.controller &&
          controller.connections[id] == null) {
        await controller.cancelOwnedAttempt(id, pending.attemptId);
        return;
      }
      if (!mounted ||
          navigation != _navigationGeneration ||
          controller != widget.controller ||
          !_currentPrompt(id, home) ||
          input?.nonce != pending.nonce ||
          input?.attemptId != pending.attemptId)
        return;
      if (phrase != null)
        await widget.controller.providePassphrase(id, pending, phrase);
      else
        await widget.controller.cancel(id, pending.attemptId);
    } finally {
      phrase = null;
      _mobilePrompt = null;
      _promptOpen = false;
      if (mounted) _changed();
    }
  }

  String _state(ConnectionState state) => switch (state) {
    ConnectionState.disconnected => 'Не подключён',
    ConnectionState.connecting => 'Подключаемся',
    ConnectionState.needTrust => 'Ожидает подтверждения ключа',
    ConnectionState.needPassphrase =>
      _mobile ? 'Нужна парольная фраза' : 'Ожидает passphrase',
    ConnectionState.authenticating => 'Проверяем учётные данные',
    ConnectionState.cancelled =>
      _mobile ? 'Не подключён' : 'Подключение отменено',
    ConnectionState.connected => 'Подключён',
    ConnectionState.failed => 'Ошибка подключения',
  };
  Widget _details(ProfileDetails d) {
    final p = d.profile,
        c = d.connection,
        t = d.trust,
        challenge = t.challenge ?? c.challenge;
    return DeckFormSection(
      title: _mobile ? 'Параметры SSH' : p.displayName,
      description: _mobile ? null : '${p.username}@${p.host}:${p.port}',
      children: [
        if (widget.controller.catalogSnapshot case final snapshot?
            when snapshot.profileRevisions[p.profileId] == p.revision)
          ..._catalogDetails(snapshot, p.profileId),
        if (widget.monitoring != null)
          ListenableBuilder(
            listenable: widget.monitoring!,
            builder: (_, _) => MonitoringReadings(
              detailsOnly: true,
              reportedFailure: c.reconnectAttempt == null
                  ? c.failureCode
                  : null,
              snapshot: widget.monitoring!.snapshot(p.profileId),
              now: widget.monitoring!.now,
            ),
          ),
        if (c.reconnectReason case final reason?)
          DeckNotice(
            title: 'Причина последнего разрыва SSH',
            message: switch (reason) {
              ReconnectReason.pingTimeout =>
                'Проверка SSH не завершилась за 10 секунд.',
              ReconnectReason.pingError => 'Ошибка при проверке связи по SSH.',
              ReconnectReason.transportClosed => 'SSH-соединение закрылось.',
            },
            nextStep: c.state == ConnectionState.connected
                ? 'Соединение восстановлено.'
                : 'Проверьте доступность сервера и сети.',
            tone: DeckTone.neutral,
          ),
        if (c.reconnectAttempt != null)
          DeckNotice(
            title: 'Восстанавливаем SSH-соединение',
            message: 'Автоматическая попытка ${c.reconnectAttempt}.',
            nextStep: 'Остановить подключение можно в шапке сервера.',
            tone: DeckTone.neutral,
          ),
        if (c.failureCode != null && c.reconnectAttempt == null)
          DeckNotice(
            title: 'Состояние подключения',
            message: OperationPresentation.of(OperationFailure(c.failureCode!))
                .message,
            nextStep: OperationPresentation.of(OperationFailure(c.failureCode!))
                .nextStep,
            tone: DeckTone.error,
          ),
        DeckKeyValue(
          label: 'Способ входа',
          value: p.authKind == AuthKind.password
              ? 'Пароль'
              : 'Приватный ключ SSH',
        ),
        DeckKeyValue(
          label: 'Политика SSH',
          value: p.allowClassicalSsh
              ? 'Классический обмен разрешён'
              : 'Гибридный обмен обязателен',
        ),
        if (c.negotiatedKex != null)
          DeckKeyValue(
            label: 'Согласованный обмен ключами',
            value: c.negotiatedKex!,
          ),
        if (c.negotiatedKex != null &&
            c.negotiatedKex != 'mlkem768x25519-sha256')
          const DeckNotice(
            title: 'Классический обмен ключами',
            message: 'Это соединение не защищает конфиденциальность записанного трафика от будущего квантового компьютера.',
            tone: DeckTone.warning,
          ),
        DeckButton(
          onPressed: widget.controller.pending ? null : () => _setClassical(p),
          child: Text(
            p.allowClassicalSsh
                ? 'Требовать гибридный SSH'
                : 'Разрешить классический SSH…',
          ),
        ),
        if (t.acceptedFingerprint != null)
          DeckKeyValue(label: 'Доверенный ключ', value: t.acceptedFingerprint!),
        if (t.changed)
          DeckNotice(
            title: 'Ключ сервера изменился',
            message:
                'Доверенный: ${t.acceptedFingerprint ?? "—"}\nНаблюдаемый: ${t.observedFingerprint ?? "—"}\nПеред решением проверьте ключ через доверенный источник.',
            tone: DeckTone.warning,
          ),
        if (t.changed && challenge == null)
          const Text(
            'Для нового подтверждения повторите подключение. После решения о замене подключитесь снова.',
          ),
      ],
    );
  }

  Widget _connectionActions(ProfileDetails details) {
    final controller = widget.controller;
    final profile = details.profile;
    final connection = details.connection;
    final input = connection.pendingInput;
    final challenge = _mobile && input != null
        ? null
        : details.trust.challenge ?? connection.challenge;
    final attemptId = connection.attemptId;
    final sessionId = connection.sessionId;
    final activeAttempt = switch (connection.state) {
      ConnectionState.connecting ||
      ConnectionState.authenticating ||
      ConnectionState.needTrust ||
      ConnectionState.needPassphrase => true,
      _ => connection.reconnectAttempt != null,
    };
    final canCancel = activeAttempt && attemptId != null && sessionId == null;
    final (String? label, VoidCallback? action) = switch ((challenge, input)) {
      (final TrustChallenge key, _) => (
        switch (key.kind) {
          TrustKind.first =>
            key.confirmKnown ? 'Подтвердить вход' : 'Проверить и принять ключ',
          TrustKind.replace => 'Проверить замену ключа',
          TrustKind.retain => 'Подтвердить прежний ключ',
        },
        () => _trust(profile, key),
      ),
      (_, final PendingInput pending) => (
        'Ввести парольную фразу',
        () => _phrase(profile.profileId, pending),
      ),
      _ when canCancel => (
        'Отменить подключение',
        () => controller.cancel(profile.profileId, attemptId),
      ),
      _ when sessionId != null => (
        'Отключиться',
        () => controller.disconnect(profile.profileId, sessionId),
      ),
      _ when !activeAttempt && connection.state != ConnectionState.connected =>
        ('Подключиться', () => controller.connect(profile)),
      _ => (null, null),
    };
    return DeckActions(
      children: [
        DeckStatus(
          label: _state(connection.state),
          tone: connection.state == ConnectionState.connected
              ? DeckTone.available
              : DeckTone.neutral,
        ),
        if (label != null)
          DeckButton(
            kind: DeckButtonKind.primary,
            onPressed: controller.pending ? null : action,
            child: Text(label),
          ),
        if (canCancel && (challenge != null || input != null))
          DeckButton(
            onPressed: controller.pending
                ? null
                : () => controller.cancel(profile.profileId, attemptId),
            child: const Text('Отменить подключение'),
          ),
      ],
    );
  }

  ({String label, IconData icon, DeckTone tone, bool text}) _rowStatus(
    ProfileView p,
  ) {
    final c = widget.controller, trust = c.trusts[p.profileId];
    if (trust?.changed == true)
      return (
        label: 'Ключ сервера изменился',
        icon: Icons.key_outlined,
        tone: DeckTone.warning,
        text: true,
      );
    final sample = widget.monitoring?.snapshot(p.profileId);
    final observed = sample?.connectionRevision == p.connectionRevision
        ? sample
        : null;
    final connection = observed?.connection ?? c.connections[p.profileId];
    if (connection == null)
      return (
        label: 'Состояние подключения неизвестно',
        icon: Icons.help_outline,
        tone: DeckTone.unknown,
        text: false,
      );
    if (connection.reconnectAttempt != null)
      return (
        label: 'Переподключение ${connection.reconnectAttempt}',
        icon: Icons.sync,
        tone: DeckTone.neutral,
        text: true,
      );
    if (connection.state == ConnectionState.failed)
      return (
        label: connection.failureCode == FailureCode.networkError
            ? 'Связь потеряна'
            : 'Ошибка подключения',
        icon: Icons.link_off,
        tone: DeckTone.error,
        text: true,
      );
    if (connection.state == ConnectionState.needTrust ||
        (trust != null &&
            trust.acceptedFingerprint == null &&
            (connection.state == ConnectionState.disconnected ||
                connection.state == ConnectionState.cancelled)))
      return (
        label: 'Требуется проверка ключа',
        icon: Icons.key_outlined,
        tone: DeckTone.warning,
        text: false,
      );
    if (connection.state == ConnectionState.needPassphrase)
      return (
        label: _mobile ? 'Нужна парольная фраза' : 'Ожидает passphrase',
        icon: Icons.password_outlined,
        tone: DeckTone.warning,
        text: false,
      );
    if (connection.state == ConnectionState.connected) {
      if (observed?.hasCritical(widget.monitoring!.now) == true)
        return (
          label: 'Порог нагрузки достигнут',
          icon: Icons.error_outline,
          tone: DeckTone.error,
          text: true,
        );
      if (observed?.isPartial(widget.monitoring!.now) == true)
        return (
          label: 'Частичные данные',
          icon: Icons.warning_amber_rounded,
          tone: DeckTone.warning,
          text: false,
        );
      return (
        label: 'SSH: подключён',
        icon: Icons.power_outlined,
        tone: DeckTone.available,
        text: false,
      );
    }
    return (
      label: _state(connection.state),
      icon:
          connection.state == ConnectionState.connecting ||
              connection.state == ConnectionState.authenticating
          ? Icons.sync
          : Icons.link_off,
      tone: DeckTone.neutral,
      text: false,
    );
  }

  Widget _server(
    ProfileView p,
    ProfileController c, {
    VoidCallback? beforeSelect,
  }) {
    final status = _rowStatus(p);
    final manualLogin =
        !_mobile &&
        c.selected != p.profileId &&
        c.catalogSnapshot?.blockedProfiles.contains(p.profileId) == true;
    final labels = [
      if (_mobile)
        status.tone == DeckTone.available ? 'Онлайн' : status.label
      else if (status.text)
        status.label,
      if (manualLogin) _manualLogin,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Tooltip(
        message: p.displayName,
        excludeFromSemantics: true,
        child: DeckListItem(
          compact: true,
          error: status.tone == DeckTone.error,
          title: p.displayName,
          description: '${p.username}@${p.host}:${p.port}',
          statusLabel: labels.isEmpty ? null : labels.join('\n'),
          leading: c.selecting
              ? Checkbox(
                  value: c.bulkIds.contains(p.profileId),
                  onChanged: c.pending
                      ? null
                      : (_) => c.toggleSelection(p.profileId),
                )
              : const Icon(Icons.dns_outlined, size: 18),
          trailing: DeckStatus(
            label: status.label,
            icon: status.icon,
            iconOnly: true,
            tone: status.tone,
          ),
          selected: c.selecting
              ? c.bulkIds.contains(p.profileId)
              : c.selected == p.profileId,
          onTap: () {
            if (c.selecting) {
              c.toggleSelection(p.profileId);
              return;
            }
            beforeSelect?.call();
            unawaited(_selectServer(p.profileId));
          },
        ),
      ),
    );
  }

  bool get _mobile => widget.capabilities == PlatformCapabilities.android;

  Widget _sidebar(ProfileController c) {
    final visible = c.visibleProfiles;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckListItem(
          compact: true,
          title: 'Обзор',
          leading: const Icon(Icons.dashboard_outlined),
          selected: c.selected == null,
          onTap: _clearSelection,
        ),
        Row(
          children: [
            const Expanded(child: Text('Серверы')),
            if (widget.onImport != null)
              IconButton(
                tooltip: 'Импорт серверов',
                icon: const Icon(Icons.file_upload_outlined),
                onPressed: c.canCreate
                    ? () => _openApplicationPage(widget.onImport)
                    : null,
              ),
            IconButton(
              tooltip: 'Добавить сервер',
              icon: const Icon(Icons.add),
              onPressed: c.canCreate ? () => _edit() : null,
            ),
          ],
        ),
        DeckSearch(controller: _search, onChanged: c.setQuery),
        const SizedBox(height: 12),
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _catalogTools(c, visible.length)),
              if (c.loading)
                const SliverToBoxAdapter(
                  child: DeckStatus(label: 'Загружаем серверы', pending: true),
                )
              else if (c.error == null &&
                  c.catalogError == null &&
                  visible.isEmpty)
                SliverToBoxAdapter(
                  child: Text(
                    c.items.isEmpty
                        ? 'Серверов пока нет'
                        : 'Серверы не найдены',
                  ),
                ),
              SliverList.builder(
                itemCount: visible.length,
                itemBuilder: (_, i) => _server(visible[i], c),
              ),
            ],
          ),
        ),
        DeckButton(
          onPressed: widget.onApplicationSettings == null
              ? null
              : _applicationSettings,
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(Icons.settings_outlined)),
              SizedBox(width: 8),
              Flexible(child: Text('Настройки приложения')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _error(ProfileController c) => DeckNotice(
    title: 'Операция не выполнена',
    message: OperationPresentation.of(c.error!).message,
    nextStep: OperationPresentation.of(c.error!).nextStep,
    tone: DeckTone.error,
    actions: [DeckButton(onPressed: c.refresh, child: const Text('Обновить'))],
  );

  Widget _profileMenu(ProfileController c, ProfileDetails d) =>
      PopupMenuButton<_ProfileAction>(
        tooltip: 'Действия профиля',
        enabled: !c.pending,
        onSelected: (action) {
          final current = c.details?.profile;
          if (c != widget.controller ||
              c.selected != d.profile.profileId ||
              current?.revision != d.profile.revision) {
            return;
          }
          switch (action) {
            case _ProfileAction.edit:
              unawaited(_edit(d.profile));
            case _ProfileAction.delete:
              unawaited(_delete(d.profile));
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: _ProfileAction.edit,
            child: Text('Изменить профиль'),
          ),
          PopupMenuItem(
            value: _ProfileAction.delete,
            child: Text('Удалить профиль'),
          ),
        ],
      );

  Widget _mobilePage(
    Widget body, {
    VoidCallback? back,
    required String title,
    required Object page,
    Widget? footer,
    Widget? menu,
  }) {
    void goBack() {
      FocusManager.instance.primaryFocus?.unfocus();
      if (back != null) {
        back();
      } else {
        unawaited(_clearSelection());
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) goBack();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              BackButton(onPressed: goBack),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ?menu,
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              key: PageStorageKey((widget.controller.selected, page)),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 24),
              child: body,
            ),
          ),
          ?footer,
        ],
      ),
    );
  }

  Widget _workspace(ProfileController c) {
    final d = c.details;
    final visibleSections = _visibleSections;
    final section = visibleSections.contains(_section)
        ? _section
        : _ServerSection.software;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.runtimeNotice != null) widget.runtimeNotice!,
        if (widget.monitoring != null)
          MonitoringControls(owner: widget.monitoring!),
        if (c.error != null) _error(c),
        if (c.selected == null && !_mobile && c.items.isNotEmpty)
          _Overview(panel: this, state: _overview)
        else if (c.selected == null && !c.loading)
          DeckNotice(
            title: 'Выберите сервер',
            message: 'Выберите сервер слева или добавьте новый.',
            actions: [
              if (!_mobile && !c.loading && c.error == null && c.items.isEmpty)
                DeckButton(
                  onPressed: c.canCreate ? () => _edit() : null,
                  child: const Text('Добавить сервер'),
                ),
            ],
          ),
        if (c.selected != null && d == null)
          const DeckStatus(label: 'Загружаем сервер', pending: true),
        if (d != null && d.profile.profileId == c.selected) ...[
          Semantics(
            container: true,
            explicitChildNodes: true,
            label: 'Подключение сервера',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mobile)
                  Text(
                    '${d.profile.username}@${d.profile.host}:${d.profile.port}',
                  )
                else
                  DeckSectionHeader(
                    title: d.profile.displayName,
                    description:
                        '${d.profile.username}@${d.profile.host}:${d.profile.port}',
                    trailing: Wrap(
                      children: [
                        _profileMenu(c, d),
                        IconButton(
                          tooltip: 'Снять выбор сервера',
                          icon: const Icon(Icons.close),
                          onPressed: _clearSelection,
                        ),
                      ],
                    ),
                  ),
                if (!_mobile &&
                    c.catalogSnapshot?.blockedProfiles.contains(
                          d.profile.profileId,
                        ) ==
                        true)
                  const DeckNotice(
                    message: _manualLogin,
                    tone: DeckTone.neutral,
                  ),
                _connectionActions(d),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (widget.monitoring != null)
            MonitoringReadings(
              compact: true,
              snapshot: widget.monitoring!.snapshot(d.profile.profileId),
              now: widget.monitoring!.now,
            ),
          const SizedBox(height: 16),
          DeckTabs(
            labels: [for (final entry in visibleSections) entry.label],
            icons: [for (final entry in visibleSections) entry.icon],
            selected: visibleSections.indexOf(section),
            onSelected: (v) => unawaited(_changeSection(visibleSections[v])),
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
    final hasProfile = d != null && d.profile.profileId == c.selected;
    if (hasProfile &&
        section == _ServerSection.console &&
        widget.consoles != null) {
      return ConsoleView(
        workspaceHeader: header,
        key: ValueKey('console-${d.profile.profileId}'),
        owner: widget.consoles!,
        profileId: d.profile.profileId,
        connectionRevision: d.profile.connectionRevision,
        serverLabel: d.profile.displayName,
        username: d.profile.username,
      );
    }
    if (_mobile &&
        hasProfile &&
        section == _ServerSection.software &&
        widget.software != null) {
      return SoftwareView(
        key: ValueKey('software-${d.profile.profileId}'),
        onConfig: _configNavigation(d),
        initialSoftwareId: _returnCard,
        owner: widget.software!,
        actor: c.actor,
        profile: d.profile,
        newId: c.newId,
        mobilePage: (body, page, back, footer) => _mobilePage(
          footer: footer,
          menu: back == null ? _profileMenu(c, d) : null,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (back == null)
                header
              else
                Text(
                  '${d.profile.username}@${d.profile.host}:${d.profile.port}',
                ),
              body,
            ],
          ),
          title: d.profile.displayName,
          page: page,
          back: back,
        ),
      );
    }
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (hasProfile) ...[
          if (section == _ServerSection.files && widget.files != null)
            FilesView(
              owner: widget.files!,
              profile: d.profile,
              onBack: _filesBack,
              fromSoftware: _returnCard != null,
            )
          else if (section == _ServerSection.software &&
              widget.software != null)
            SoftwareView(
              key: ValueKey('software-${d.profile.profileId}'),
              onConfig: _configNavigation(d),
              initialSoftwareId: _returnCard,
              owner: widget.software!,
              actor: widget.controller.actor,
              profile: d.profile,
              newId: widget.controller.newId,
              onLogs:
                  !widget.capabilities.supportsJournals ||
                      widget.journals == null
                  ? null
                  : (unit) {
                      final current = widget.controller.details?.profile;
                      if (!mounted ||
                          current?.profileId != d.profile.profileId ||
                          current?.connectionRevision !=
                              d.profile.connectionRevision)
                        return;
                      setState(() {
                        _journalIntent = (
                          d.profile.profileId,
                          d.profile.connectionRevision,
                          unit,
                        );
                        _section = _ServerSection.journals;
                      });
                    },
              onConsole:
                  !widget.capabilities.supportsConsole ||
                      widget.consoles == null
                  ? null
                  : () => setState(() => _section = _ServerSection.console),
            )
          else if (section == _ServerSection.operations)
            OperationView(
              key: ValueKey(
                'operations-${d.profile.profileId}-${d.profile.connectionRevision}',
              ),
              owner: widget.commands!,
              actor: c.actor,
              profileId: d.profile.profileId,
              serverLabel: d.profile.displayName,
              onRevoke: widget.onRevokeOperationGrant!,
              onReconcile: () {
                if (c.selected == d.profile.profileId &&
                    c.details?.profile.connectionRevision ==
                        d.profile.connectionRevision)
                  unawaited(_selectServer(d.profile.profileId));
              },
            )
          else if (section == _ServerSection.settings)
            _details(d)
          else if (section == _ServerSection.journals &&
              widget.journals != null)
            JournalView(
              key: ValueKey('journals-${d.profile.profileId}'),
              owner: widget.journals!,
              profileId: d.profile.profileId,
              connectionRevision: d.profile.connectionRevision,
              initialEntry:
                  _event?.profileId == d.profile.profileId &&
                      _event?.revision == d.profile.connectionRevision
                  ? _event?.target
                  : null,
              initialService:
                  _journalIntent?.$1 == d.profile.profileId &&
                      _journalIntent?.$2 == d.profile.connectionRevision
                  ? _journalIntent?.$3
                  : null,
            )
          else if (section == _ServerSection.monitoring &&
              widget.monitoring != null)
            MonitoringHistoryPanel(
              key: ValueKey('history-${d.profile.profileId}'),
              owner: widget.monitoring!,
              profileId: d.profile.profileId,
              connectionRevision: d.profile.connectionRevision,
            )
          else
            DeckNotice(
              title: section.label,
              message:
                  'Раздел пока недоступен для сервера «${d.profile.displayName}».',
            ),
        ],
      ],
    );
    if (_mobile)
      return _mobilePage(
        content,
        title: hasProfile ? d.profile.displayName : 'Серверы',
        menu: hasProfile ? _profileMenu(c, d) : null,
        page: section,
        back: section == _ServerSection.files ? _filesBack : null,
      );
    return SingleChildScrollView(
      key: c.selected == null
          ? PageStorageKey(_overview)
          : ValueKey(c.selected),
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final listenables = [
      widget.controller,
      if (widget.monitoring != null) widget.monitoring!,
    ];
    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final c = widget.controller;
        final home = _mobile && c.selected == null;
        if (_mobile && widget.monitoring != null) {
          // Revisit queued challenges when the foreground, drawer or route changes.
          ModalRoute.of(context);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || widget.controller != c) return;
            final prompt = _mobilePrompt;
            if (prompt != null && _ownedRoutes.isNotEmpty && !c.pending) {
              final (:id, :token, :home) = prompt;
              // The list and the selected profile are read separately. Never
              // dismiss a newer details prompt using the older list snapshot.
              final detail = c.details?.profile.profileId == id
                  ? c.details
                  : null;
              final connection = home ? c.connections[id] : detail?.connection;
              final trust = home ? null : detail?.trust;
              // A failed list read is not confirmation that the attempt ended.
              if (home &&
                  connection == null &&
                  c.items.any((p) => p.profileId == id))
                return;
              final request = trust?.challenge ?? connection?.challenge;
              final phrase = connection?.pendingInput;
              if ((request == null ||
                      _token(id, request.attemptId, request.nonce) != token) &&
                  (phrase == null ||
                      _token(id, phrase.attemptId, phrase.nonce) != token)) {
                _removeOwnedDialogs();
              }
            }
            _offerPrompt();
          });
        }
        return FoundationShell(
          key: _mobile ? ObjectKey(c) : null,
          navigationDrawer: home ? _MobileServersDrawer(panel: this) : null,
          state: ReadinessState.ready,
          singlePane: _mobile,
          sidebar: _mobile ? const SizedBox.shrink() : _sidebar(c),
          child: home
              ? _Overview(panel: this, state: _overview)
              : _workspace(c),
          status: widget.applicationStatus,
        );
      },
    );
  }

  @override
  void dispose() {
    _retireWorkspace();
    _workspaceOpen = false;
    WidgetsBinding.instance.removeObserver(this);
    _interactive.dispose();
    widget.controller.removeListener(_changed);
    _search.dispose();
    super.dispose();
  }
}

/// A closed route retains this tiny lease until its own connect reply arrives.
/// No route/widget references survive here, and cancellation targets only the
/// admitted attempt ID through the canonical backend fences.
final class _VerificationLease {
  _VerificationLease(this.controller, this.profileId);
  final ProfileController controller;
  final String profileId;
  ConnectionView? _admitted;
  bool closed = false, _cancelled = false;
  void admit(ConnectionView connection) {
    _admitted = connection;
    if (closed) _cancel();
  }

  void close({ConnectionView? current}) {
    closed = true;
    if (current?.sessionId != null ||
        current?.state == ConnectionState.connected) {
      _cancelled = true;
      return;
    }
    _cancel();
  }

  void _cancel() {
    final connection = _admitted;
    if (_cancelled ||
        connection?.attemptId == null ||
        connection?.sessionId != null ||
        connection?.state == ConnectionState.connected)
      return;
    _cancelled = true;
    unawaited(controller.cancelOwnedAttempt(profileId, connection!.attemptId!));
  }
}

/// The route owns its secret controller until its actual unmount, including exit animation.
class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({
    required this.mobile,
    required this.enabled,
    this.target,
  });
  final bool enabled;
  final String? target;
  final bool mobile;
  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _value = TextEditingController();
  bool _submitted = false;
  void _close({required bool submit}) {
    if (_submitted || ModalRoute.of(context)?.isCurrent != true) return;
    _submitted = true;
    final phrase = submit ? _value.text : null;
    _value.clear();
    Navigator.pop(context, phrase);
  }

  @override
  Widget build(BuildContext context) => DeckDialogLayout(
    title: widget.mobile
        ? ['Парольная фраза приватного ключа', ?widget.target].join(' · ')
        : 'Passphrase приватного ключа',
    child: DeckTextField(
      label: widget.mobile ? 'Парольная фраза' : 'Passphrase',
      controller: _value,
      secret: true,
    ),
    actions: [
      DeckButton(
        onPressed: () => _close(submit: false),
        child: const Text('Отмена'),
      ),
      DeckButton(
        onPressed: widget.enabled ? () => _close(submit: true) : null,
        child: const Text('Продолжить'),
      ),
    ],
  );
  @override
  void dispose() {
    _value.clear();
    _value.dispose();
    super.dispose();
  }
}
