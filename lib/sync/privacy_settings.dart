import 'package:flutter/material.dart';

import '../ui/deck_components.dart';
import 'privacy_policy_link.dart';
import 'sync_origin.dart';
import 'sync_repository.dart';
import 'sync_owner.dart';
import 'sync_transport.dart';
import 'sync_wire.dart';

const _unavailableCatalog =
    '\nКаталог серверов недоступен. Он останется на устройстве без изменений.';

class PrivacySettings extends StatefulWidget {
  const PrivacySettings({super.key, required this.owner});
  final SyncOwner owner;

  @override
  State<PrivacySettings> createState() => _PrivacySettingsState();
}

class _PrivacySettingsState extends State<PrivacySettings> {
  late final _address = TextEditingController(text: 'https://serverdeck.ru');
  final _code = TextEditingController();
  SyncCancellation? _active;
  bool _busy = false, _showRemoval = false;
  String? _message;
  String? _proofOrigin;
  String? _retryAccount;

  @override
  void dispose() {
    _active?.cancel();
    _code.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _run(bool deleting) async {
    if (_busy) return;
    final owner = widget.owner;
    final state = owner.repository.domain.read((r) => r.syncState);
    final bindingGeneration = state.identityGeneration;
    final cancel = _active = SyncCancellation();
    String? result;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final origin = normalizeSyncServiceOrigin(
        state.enabled ? state.serviceOrigin! : _address.text,
      );
      AccountDeletionProof? proof;
      SyncDisconnectPreview? preview;
      if (deleting) {
        if (_proofOrigin != origin.value) {
          result = 'Сначала получите код с подтверждённого адреса сервиса.';
          return;
        }
        try {
          proof = AccountDeletionProof.parse(_code.text.trim());
        } catch (_) {
          result = 'Введите полный код со страницы подтверждения.';
          return;
        }
        if ((_retryAccount != null && _retryAccount != proof.accountId) ||
            (state.enabled && state.accountId != proof.accountId)) {
          result = _retryAccount == null
              ? 'Код выдан другому аккаунту.'
              : 'Код выдан другому аккаунту. Результат удаления аккаунта $_retryAccount остаётся неизвестным.';
          return;
        }
        if (state.enabled) preview = await owner.lifecycle!.preview();
      }
      if (!mounted || cancel.cancelled) return;
      final discard = preview?.requiresPreviousResolution ?? false;
      if (discard && !await _confirmDiscard()) return;
      if (!mounted || cancel.cancelled) return;
      final accepted = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: Text(
            deleting ? 'Удалить аккаунт ServerDeck?' : 'Подтвердить личность?',
          ),
          content: Text(
            deleting
                ? 'Сервис ${origin.value}\nАккаунт ${proof!.accountId}\n\nОблачные данные будут удалены, доступ всех устройств отозван. Локальные SSH-профили, карточки и VK ID сохранятся. Остаточные резервные копии хранятся до 30 суток.'
                      '${preview?.catalogAvailable == false ? _unavailableCatalog : ''}'
                      '${discard ? '\nДля сохранения текущего набора будет удалена предыдущая отсоединённая копия данных синхронизации.' : ''}'
                : 'Откроется сервис ${origin.value}. После подтверждения через VK ID вернитесь с одноразовым кодом.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            DeckButton(
              kind: deleting ? DeckButtonKind.danger : DeckButtonKind.primary,
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                deleting
                    ? (discard
                          ? 'Удалить аккаунт и предыдущую копию'
                          : 'Удалить аккаунт')
                    : 'Открыть сервис',
              ),
            ),
          ],
        ),
      );
      if (!mounted || cancel.cancelled || accepted != true) return;
      if (owner.repository.domain.read((r) => r.syncState.identityGeneration) !=
          bindingGeneration) {
        result = 'Привязка изменилась. Повторите подтверждение.';
        return;
      }
      if (deleting) {
        _retryAccount = proof!.accountId;
        await owner.lifecycle!.eraseAccount(
          origin,
          proof,
          preview: preview,
          discardPreviousDetached: discard,
          cancel: cancel,
        );
        result = 'Облачный аккаунт ServerDeck удалён.';
        _resetProof();
      } else {
        // Renew the secret, keeping the identity of an uncertain request.
        _code.clear();
        _proofOrigin = null;
        final uri = Uri.parse(origin.value);
        await owner.browser.openServicePage(
          serviceOrigin: uri,
          page: uri.resolve('/account/delete'),
        );
        if (!mounted || cancel.cancelled) return;
        _proofOrigin = origin.value;
        result = 'Вставьте код из браузера для завершения удаления.';
      }
    } on AccountDeletedCleanupPending {
      result = 'Облачный аккаунт удалён. Завершите локальную отвязку в настройках аккаунта.';
      if (mounted) _code.clear();
    } on SyncRemoteFailure catch (error) {
      result = error.status == 404
          ? 'На этом сервере удаление аккаунта недоступно.'
          : 'Результат удаления неизвестен. Проверьте аккаунт и код. Можно повторить запрос или отдельно отвязать только это устройство в настройках аккаунта.';
    } catch (_) {
      result = deleting
          ? 'Результат удаления неизвестен. Повторите запрос с тем же кодом в течение пяти минут или получите новый код.'
          : 'Не удалось открыть сервис. Проверьте HTTPS-адрес и повторите.';
    } finally {
      if (mounted && identical(_active, cancel)) {
        setState(() {
          _busy = false;
          _active = null;
          _message = result;
        });
      }
    }
  }

  void _resetProof() {
    _proofOrigin = null;
    _retryAccount = null;
    if (mounted) _code.clear();
  }

  Future<bool> _confirmDiscard() async =>
      await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: const Text('Удалить предыдущую отсоединённую копию?'),
          content: const Text(
            'Для сохранения текущих данных нужно освободить место предыдущего набора. Отмена сохранит обе копии.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            DeckButton(
              kind: DeckButtonKind.danger,
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Удалить предыдущую копию'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _detach() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final lifecycle = widget.owner.lifecycle!;
      final preview = await lifecycle.preview();
      if (!mounted) return;
      final discard = preview.requiresPreviousResolution;
      if (discard && !await _confirmDiscard()) return;
      if (!mounted) return;
      final accepted = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: const Text('Отвязать только это устройство?'),
          content: Text(
            'Профили и карточки останутся на устройстве. Это действие не подтверждает удаление облачного аккаунта.'
            '${preview.catalogAvailable ? '' : _unavailableCatalog}'
            '${discard ? ' Предыдущая отсоединённая копия будет удалена.' : ''}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена'),
            ),
            DeckButton(
              kind: discard ? DeckButtonKind.danger : DeckButtonKind.secondary,
              onPressed: () => Navigator.pop(context, true),
              child: Text(
                discard ? 'Отвязать и удалить предыдущую копию' : 'Отвязать',
              ),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
      await lifecycle.disconnect(preview, discardPreviousDetached: discard);
      if (mounted) setState(() => _message = 'Локальная отвязка завершена.');
    } catch (_) {
      if (mounted)
        setState(
          () => _message =
              'Не удалось завершить локальную отвязку. Повторите попытку.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<SyncAuthView>(
    stream: widget.owner.changes,
    builder: (context, _) {
      final binding = widget.owner.repository.domain.read((r) => r.syncState);
      return SingleChildScrollView(
        child: DeckFormSection(
          title: 'Конфиденциальность',
          children: [
            PrivacyPolicyLink(
              owner: widget.owner,
              origin: 'https://serverdeck.ru',
            ),
            if (binding.enabled && binding.serviceOrigin == null)
              const DeckNotice(
                message: 'Адрес сервиса недоступен. Удаление аккаунта заблокировано.',
                tone: DeckTone.error,
              )
            else if (!_showRemoval &&
                binding.errorCode != syncErasurePending &&
                widget.owner.lifecycle?.cloudDeletionConfirmed != true)
              DeckButton(
                onPressed: () => setState(() => _showRemoval = true),
                child: const Text('Перейти к удалению аккаунта'),
              )
            else ...[
              const Text('Удалить аккаунт ServerDeck'),
              if (binding.enabled)
                DeckKeyValue(label: 'Сервис', value: binding.serviceOrigin!)
              else
                DeckTextField(
                  label: 'Адрес сервиса',
                  controller: _address,
                  onChanged: (_) => setState(() {
                    _resetProof();
                    _message = null;
                  }),
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                ),
              if (widget.owner.lifecycle?.cloudDeletionConfirmed == true)
                const DeckNotice(
                  message:
                      'Облачный аккаунт удалён. Завершите локальную отвязку.',
                )
              else ...[
                if (binding.errorCode == syncErasurePending)
                  const DeckNotice(
                    message: 'Результат удаления неизвестен. Повторите запрос с исходным кодом или отвяжите только это устройство.',
                  ),
                DeckButton(
                  onPressed: _busy ? null : () => _run(false),
                  child: const Text('Получить код удаления'),
                ),
                TextField(
                  controller: _code,
                  enabled: !_busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Одноразовый код удаления',
                  ),
                ),
                DeckButton(
                  onPressed: _busy ? null : () => _run(true),
                  child: const Text('Удалить аккаунт ServerDeck'),
                ),
              ],
            ],
            if (binding.enabled && syncIsDisconnectMarker(binding.errorCode))
              DeckButton(
                onPressed: _busy ? null : _detach,
                child: const Text('Отвязать только это устройство'),
              ),
            if (_message != null) DeckNotice(message: _message!),
          ],
        ),
      );
    },
  );
}
