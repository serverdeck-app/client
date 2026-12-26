import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../ui/deck_components.dart';
import 'sync_key_transfer.dart';
import 'sync_qr_camera.dart';
import 'sync_recovery.dart';

/// C10/11/12/13/14/16/17/18/24. Secret exists only in this explicit dialog.
class SyncQrDialog extends StatefulWidget {
  const SyncQrDialog({
    super.key,
    required this.owner,
    this.transfer,
    this.capture,
    this.createCameraDriver,
    this.canDisplay,
    this.manual = false,
  });
  final SyncVaultOwner owner;
  final SyncKeyTransfer? transfer;
  final SyncQrImportCapture? capture;
  final SyncQrCameraDriver Function()? createCameraDriver;
  final bool Function()? canDisplay;
  final bool manual;
  @override
  State<SyncQrDialog> createState() => _SyncQrDialogState();
}

class _SyncQrDialogState extends State<SyncQrDialog>
    with WidgetsBindingObserver {
  StreamSubscription<SyncVaultView>? _subscription;
  late SyncQrImportCapture? _capture;
  late final int _generation;
  SyncKeyTransfer? _candidate;
  Timer? _timer;
  bool _closed = false, _busy = false;
  String? _error;
  late bool _manual = widget.manual;
  final _input = TextEditingController();
  String? _copyStatus;
  Future<void> _copy() async {
    if (_closed || !_display || !_current()) return;
    String status;
    try {
      await Clipboard.setData(
        ClipboardData(text: widget.transfer!.recoveryCode),
      );
      status = 'Ключ скопирован';
    } catch (_) {
      status = 'Не удалось скопировать ключ';
    }
    if (mounted && !_closed && _current()) setState(() => _copyStatus = status);
  }

  void _acceptText() {
    if (_closed || _busy || !_current()) return;
    try {
      final key = SyncRecoveryCodec.decode(_input.text);
      try {
        _candidate = SyncKeyTransfer.fromKey(_capture!.identity, key);
      } finally {
        key.fillRange(0, key.length, 0);
      }
      _input.clear();
      unawaited(_unlock());
    } catch (_) {
      setState(
        () => _error = 'Ключ хранилища не подходит. Скопируйте строку целиком.',
      );
    }
  }

  bool get _display => widget.transfer != null;
  @override
  void initState() {
    super.initState();
    _capture = widget.capture;
    _generation = widget.owner.actionGeneration;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer(Duration(seconds: _display ? 60 : 120), _close);
    _subscription = widget.owner.changes.listen((_) {
      if (!_current()) _close();
    });
  }

  bool _current() {
    final owner = widget.owner;
    if (_display)
      return (widget.canDisplay?.call() ?? true) &&
          owner.actionGeneration == _generation &&
          owner.view.phase == SyncVaultPhase.ready;
    if (_busy)
      return owner.actionGeneration == _capture!.generation + 1 &&
          {
            SyncVaultPhase.unlocking,
            SyncVaultPhase.error,
          }.contains(owner.view.phase);
    return owner.isQrImportCurrent(_capture!);
  }

  bool get _ownsUnlock =>
      _busy &&
      widget.owner.actionGeneration == _capture!.generation + 1 &&
      widget.owner.view.phase == SyncVaultPhase.unlocking;

  void _close({bool popped = false}) {
    if (_closed || !mounted) return;
    _closed = true;
    _input.clear();
    _candidate?.dispose();
    _candidate = null;
    widget.transfer?.dispose();
    if (_ownsUnlock) widget.owner.lock();
    setState(() {});
    if (popped) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent == true) Navigator.of(context).pop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The camera adapter handles the bounded permission-related inactive state.
    if (state == AppLifecycleState.resumed) return;
    if (!_display &&
        !_manual &&
        state == AppLifecycleState.inactive &&
        _candidate == null)
      return;
    _close();
  }

  void _detected(String value) {
    if (_closed || _busy || _candidate != null || _error != null || !_current())
      return;
    try {
      final transfer = SyncKeyTransfer.parse(value, _capture!.identity);
      if (!_current()) {
        transfer.dispose();
        return;
      }
      setState(() => _candidate = transfer);
    } catch (_) {
      setState(
        () => _error = 'QR не подходит. Проверьте сервис, аккаунт и хранилище на обоих устройствах.',
      );
    }
  }

  Future<void> _unlock() async {
    final candidate = _candidate;
    if (_closed || _busy || candidate == null || !_current()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.owner.unlockQr(candidate, _capture!);
      if (mounted) _close();
    } catch (_) {
      if (mounted && !_closed) {
        try {
          _capture = widget.owner.captureQrImport();
        } catch (_) {
          _close();
          return;
        }
        setState(() {
          _candidate?.dispose();
          _candidate = null;
          _error =
              'Ключ не подошёл или хранилище изменилось. Данные не заменены.';
        });
      }
    } finally {
      if (mounted && !_closed) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    _candidate?.dispose();
    widget.transfer?.dispose();
    if (_ownsUnlock) widget.owner.lock();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_closed) return const SizedBox.shrink();
    if (_display && !_current()) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
      return const SizedBox.shrink();
    }
    // Back and barrier dismissal start a reverse transition before dispose.
    return PopScope<void>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _close(popped: true);
      },
      child: _dialog(),
    );
  }

  Widget _dialog() {
    return DeckDialogLayout(
      title: _display
          ? 'Передать ключ'
          : _manual
          ? 'Ввести ключ хранилища'
          : 'Сканировать ключ хранилища',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_display) ...[
            const Text(
              'QR и строка содержат один ключ расшифровки. Передавайте его только на свои устройства. Через 60 секунд окно закроется, но сохранённая копия в буфере обмена или переписке останется действительной.',
            ),
            ExcludeSemantics(
              child: QrImageView(
                data: widget.transfer!.payload,
                size: 300,
                backgroundColor: Colors.white,
                errorStateBuilder: (_, _) =>
                    const Text('Не удалось показать QR. Скопируйте ключ ниже.'),
              ),
            ),
            ExcludeSemantics(child: Text(widget.transfer!.recoveryCode)),
            if (_copyStatus != null) Text(_copyStatus!),
          ] else if (_manual) ...[
            const Text(
              'Вставьте строку из окна «Передать ключ» на другом устройстве.',
            ),
            DeckTextField(
              key: const ValueKey('vault-key-input'),
              label: 'Ключ хранилища',
              controller: _input,
              secret: true,
              enabled: !_busy,
            ),
            if (_error != null)
              DeckNotice(message: _error!, tone: DeckTone.error),
          ] else ...[
            const Text(
              'Войдите в тот же аккаунт VK. Наведите камеру на QR на другом устройстве. Ключ не передаётся серверу.',
            ),
            if (_candidate == null && _error == null)
              SyncQrCamera(
                createDriver: widget.createCameraDriver,
                onCode: _detected,
                onRetired: _close,
              ),
            if (_candidate != null)
              const Text(
                'QR проверен для этого аккаунта и хранилища. Подтвердите разблокировку.',
              ),
            if (_error != null)
              DeckNotice(message: _error!, tone: DeckTone.error),
          ],
        ],
      ),
      actions: [
        DeckButton(
          onPressed: _close,
          child: Text(_display ? 'Скрыть ключ' : 'Отмена'),
        ),
        if (_display)
          DeckButton(onPressed: _copy, child: const Text('Копировать ключ'))
        else if (_manual)
          DeckButton(
            onPressed: _busy ? null : _acceptText,
            pending: _busy,
            child: const Text('Разблокировать'),
          )
        else ...[
          DeckButton(
            onPressed: _busy
                ? null
                : () {
                    _candidate?.dispose();
                    _candidate = null;
                    setState(() {
                      _manual = true;
                      _error = null;
                    });
                  },
            child: const Text('Ввести вручную'),
          ),
          if (_error != null)
            DeckButton(
              onPressed: () => setState(() => _error = null),
              child: const Text('Сканировать снова'),
            ),
          if (_candidate != null)
            DeckButton(
              kind: DeckButtonKind.primary,
              pending: _busy,
              onPressed: _busy ? null : _unlock,
              child: const Text('Разблокировать'),
            ),
        ],
      ],
    );
  }
}
