import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../runtime/mobile_editor_actions.dart';
import '../domain/error_presentation.dart';
import '../runtime/platform_ports.dart';
import '../ui/deck_components.dart';
import 'catalog.dart';
import 'catalog_commands.dart';
import 'catalog_placement.dart';
import 'profile_controller.dart';

class ProfileForm extends StatefulWidget {
  const ProfileForm({
    super.key,
    required this.controller,
    required this.pickKey,
    this.profile,
    this.confirmDiscard,
    this.onSavingChanged,
  });
  final Future<bool> Function()? confirmDiscard;
  final ValueChanged<bool>? onSavingChanged;
  final ProfileController controller;
  final ProfileView? profile;
  final Future<Uint8List?> Function() pickKey;
  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  CatalogSnapshot? _snapshot;
  CatalogRequest? _request;
  String? _groupId, _originalGroup;
  Set<String> _tagIds = const {};
  bool _manualPort = false, _manualUser = false;
  CatalogDefaults? get _defaults =>
      _snapshot?.catalog.resolve(groupId: _groupId);

  @override
  void initState() {
    super.initState();
    if (widget.profile == null) {
      _snapshot = widget.controller.catalogSnapshot;
      _originalGroup = _groupId = widget.controller.filterGroupId;
      _suggest();
    }
  }

  void _suggest() {
    final defaults = _defaults;
    if (defaults == null) return;
    if (!_manualPort) _port.text = defaults.port.toString();
    if (!_manualUser) _user.text = defaults.username ?? '';
  }

  void _resetSuggestions() {
    setState(() {
      _manualPort = _manualUser = false;
      _suggest();
      _changed('');
    });
  }

  void _recheckCatalog() {
    final current = widget.controller.catalogSnapshot;
    if (current == null || _snapshot?.sameAccountData(current) != true) return;
    setState(() {
      _snapshot = current;
      if (!current.catalog.groups.containsKey(_groupId)) _groupId = null;
      _tagIds = _tagIds.intersection(current.catalog.tags.keys.toSet());
      _suggest();
      _changed('');
    });
  }

  late final _name = TextEditingController(
    text: widget.profile?.displayName ?? '',
  );
  late final _host = TextEditingController(text: widget.profile?.host ?? '');
  late final _port = TextEditingController(
    text: '${widget.profile?.port ?? 22}',
  );
  late final _user = TextEditingController(
    text: widget.profile?.username ?? '',
  );
  final _password = TextEditingController(),
      _passphrase = TextEditingController();
  late AuthKind _kind = widget.profile?.authKind ?? AuthKind.password;
  late String _mutationId = widget.controller.newId();
  Uint8List? _key;
  OperationFailure? _error;
  OperationFailure? _pickerError;
  bool _pending = false, _replace = false, _encryptedPhrase = false;
  bool get _mobile => widget.confirmDiscard != null;
  bool _confirming = false;
  final _focus = <OperationField, FocusNode>{};
  final _keyButton = GlobalKey();
  final _notice = GlobalKey();
  FocusNode? _node(OperationField field) =>
      _mobile ? (_focus[field] ??= FocusNode()) : null;
  bool get _dirty {
    final p = widget.profile;
    final initial =
        _snapshot?.catalog.groups.containsKey(_originalGroup) == true
        ? _snapshot!.catalog.resolve(groupId: _originalGroup)
        : null;
    return _name.text != (p?.displayName ?? '') ||
        _host.text != (p?.host ?? '') ||
        _groupId != _originalGroup ||
        _tagIds.isNotEmpty ||
        _port.text != '${p?.port ?? initial?.port ?? 22}' ||
        _user.text != (p?.username ?? initial?.username ?? '') ||
        _replace ||
        p == null &&
            (_kind != AuthKind.password ||
                _password.text.isNotEmpty ||
                _key != null);
  }

  Future<void> _cancel() async {
    if (_pending || _confirming || ModalRoute.of(context)?.isCurrent != true)
      return;
    if (_mobile && _dirty) {
      _confirming = true;
      final discard = await widget.confirmDiscard!();
      _confirming = false;
      if (!discard || !mounted || ModalRoute.of(context)?.isCurrent != true)
        return;
    }
    Navigator.pop(context);
  }

  OperationField? get _target {
    final failure = _error;
    if (!_mobile || failure == null) return null;
    if (failure.code == FailureCode.passphraseRequired ||
        failure.code == FailureCode.passphraseInvalid)
      return OperationField.passphrase;
    return failure.field;
  }

  String? _message(OperationField field) {
    if (_target != field) return null;
    if (identical(_error, _pickerError)) {
      return _error!.code == FailureCode.invalidArgument
          ? 'Выберите файл ключа размером до 1 МиБ включительно'
          : 'Не удалось прочитать файл ключа';
    }
    if (field == OperationField.authentication &&
        _kind == AuthKind.privateKey &&
        _key == null &&
        _error!.code == FailureCode.invalidArgument)
      return 'Выберите файл ключа';
    if (field == OperationField.passphrase) {
      return _error!.code == FailureCode.passphraseRequired
          ? 'Введите парольную фразу ключа'
          : 'Проверьте парольную фразу ключа';
    }
    return OperationPresentation.of(_error!).message;
  }

  void _revealError() {
    if (!_mobile || _error == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _error == null ||
          ModalRoute.of(context)?.isCurrent != true)
        return;
      final node =
          _target == OperationField.authentication &&
              _kind == AuthKind.privateKey
          ? null
          : _focus[_target];
      if (node?.context != null) node!.requestFocus();
      final target =
          node?.context ??
          (_target == OperationField.authentication
              ? _keyButton.currentContext
              : null) ??
          _notice.currentContext;
      if (target != null) Scrollable.ensureVisible(target, alignment: .45);
    });
  }

  void _changed(String _) {
    _mutationId = widget.controller.newId();
    if (_error != null) setState(() => _error = null);
  }

  void _clearKey() {
    _key?.fillRange(0, _key!.length, 0);
    _key = null;
  }

  Future<void> _pick() async {
    try {
      final bytes = await widget.pickKey();
      if (!mounted) {
        bytes?.fillRange(0, bytes.length, 0);
        return;
      }
      if (bytes != null) {
        setState(() {
          _clearKey();
          _key = bytes;
          _changed('');
        });
      }
    } catch (error) {
      final code = switch (error) {
        PlatformException() => error.code,
        CodedPlatformFailure() => error.code,
        _ => null,
      };
      if (mounted) {
        setState(() {
          _error = _pickerError = OperationFailure(
            code == 'INVALID_ARGUMENT'
                ? FailureCode.invalidArgument
                : FailureCode.storageUnavailable,
            field: OperationField.authentication,
          );
        });
      }
    }
    if (mounted) _revealError();
  }

  Future<void> _save() async {
    if (_pending) return;
    setState(() {
      _pending = true;
      _error = null;
    });
    widget.onSavingChanged?.call(true);
    AuthenticationInput? auth;
    try {
      final port = int.tryParse(_port.text);
      if (port == null || port < 1 || port > 65535)
        throw const OperationFailure(
          FailureCode.invalidArgument,
          field: OperationField.port,
        );
      if (widget.profile == null || _replace) {
        if (_kind == AuthKind.password)
          auth = PasswordInput(_password.text);
        else {
          if (_key == null)
            throw const OperationFailure(
              FailureCode.invalidArgument,
              field: OperationField.authentication,
            );
          auth = PrivateKeyInput(
            _key!,
            passphrase: _encryptedPhrase ? _passphrase.text : null,
          );
        }
      }
      final p = widget.profile;
      if (p == null &&
          widget.controller.catalogOperations != null &&
          _snapshot == null) {
        throw const OperationFailure(FailureCode.storageUnavailable);
      }
      _request = _snapshot?.request();
      final failure = p == null
          ? await widget.controller.create(
              ProfileDraft(
                displayName: _name.text,
                host: _host.text,
                port: port,
                username: _user.text,
                authentication: auth!,
              ),
              _mutationId,
              request: _request,
              groupId: _groupId,
              tagIds: _tagIds,
            )
          : await widget.controller.update(
              p,
              ProfilePatch(
                displayName: _name.text,
                host: _host.text,
                port: port,
                username: _user.text,
                authentication: auth,
              ),
              _mutationId,
            );
      if (!mounted) return;
      if (failure == null) {
        Navigator.pop(
          context,
          ProfileSaveOutcome(
            profileId: p?.profileId ?? widget.controller.lastSavedProfileId!,
            requiresConnection:
                p == null ||
                auth != null ||
                p.host != _host.text ||
                p.port != port ||
                p.username != _user.text,
          ),
        );
      } else {
        setState(() {
          _error = failure;
          if (failure.code == FailureCode.passphraseRequired)
            _encryptedPhrase = true;
        });
      }
    } on OperationFailure catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      auth?.dispose();
      _passphrase.clear();
      if (mounted) {
        widget.onSavingChanged?.call(false);
        setState(() => _pending = false);
        _revealError();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.profile == null
        ? 'Добавить сервер'
        : 'Изменить сервер';
    final form = DeckFormSection(
      title: 'Профиль SSH',
      children: [
        DeckTextField(
          label: 'Название',
          controller: _name,
          focusNode: _node(OperationField.displayName),
          error: _message(OperationField.displayName),
          enabled: !_pending,
          onChanged: _changed,
        ),
        DeckTextField(
          label: 'Хост',
          controller: _host,
          focusNode: _node(OperationField.host),
          error: _message(OperationField.host),
          enabled: !_pending,
          onChanged: _changed,
        ),
        if (_snapshot case final snapshot? when !snapshot.catalog.isEmpty)
          CatalogPlacement(
            key: ValueKey(snapshot.catalogRevision),
            catalog: snapshot.catalog,
            groupId: _groupId,
            tagIds: _tagIds,
            enabled: !_pending,
            onGroup: (id) => setState(() {
              _groupId = id;
              _suggest();
              _changed('');
            }),
            onTags: (tags) => setState(() {
              _tagIds = tags;
              _changed('');
            }),
          ),
        DeckTextField(
          label: 'Порт',
          controller: _port,
          focusNode: _node(OperationField.port),
          error: _message(OperationField.port),
          enabled: !_pending,
          onChanged: (v) {
            if (!_manualPort && _snapshot != null)
              setState(() => _manualPort = true);
            _changed(v);
          },
          keyboardType: TextInputType.number,
        ),
        DeckTextField(
          label: 'Пользователь',
          controller: _user,
          focusNode: _node(OperationField.username),
          error: _message(OperationField.username),
          enabled: !_pending,
          onChanged: (v) {
            if (!_manualUser && _snapshot != null)
              setState(() => _manualUser = true);
            _changed(v);
          },
        ),
        if (_snapshot case final snapshot?
            when snapshot.catalog.groups.isNotEmpty) ...[
          CatalogSources(
            catalog: snapshot.catalog,
            defaults: _defaults!,
            manualPort: _manualPort,
            manualUser: _manualUser,
          ),
          if (_manualUser || _manualPort)
            DeckButton(
              kind: DeckButtonKind.text,
              onPressed: _pending ? null : _resetSuggestions,
              child: const Text('Вернуть предложенные значения'),
            ),
        ],
        if (widget.controller.catalogSnapshot case final current?
            when _error?.code == FailureCode.conflict && _snapshot != null)
          DeckNotice(
            message: _snapshot!.sameAccountData(current)
                ? 'Обновите каталог и проверьте реквизиты ещё раз.'
                : 'Сменился аккаунт. Закройте форму и начните заново.',
            actions: [
              if (_snapshot!.sameAccountData(current))
                DeckButton(
                  onPressed: _pending ? null : _recheckCatalog,
                  child: const Text('Обновить каталог'),
                ),
            ],
          ),
        if (widget.profile != null)
          CheckboxListTile(
            title: const Text('Заменить учётные данные'),
            value: _replace,
            onChanged: _pending
                ? null
                : (v) => setState(() {
                    _replace = v!;
                    _password.clear();
                    _passphrase.clear();
                    _clearKey();
                    _changed('');
                  }),
          ),
        if (widget.profile == null || _replace) ...[
          DropdownButtonFormField<AuthKind>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'Способ входа'),
            items: const [
              DropdownMenuItem(value: AuthKind.password, child: Text('Пароль')),
              DropdownMenuItem(
                value: AuthKind.privateKey,
                child: Text('Приватный ключ SSH'),
              ),
            ],
            onChanged: _pending
                ? null
                : (v) => setState(() {
                    _kind = v!;
                    _password.clear();
                    _passphrase.clear();
                    _clearKey();
                    _changed('');
                  }),
          ),
          if (_kind == AuthKind.password)
            DeckTextField(
              label: 'Пароль',
              secret: true,
              controller: _password,
              focusNode: _node(OperationField.authentication),
              error: _message(OperationField.authentication),
              enabled: !_pending,
              onChanged: _changed,
            )
          else ...[
            DeckButton(
              key: _keyButton,
              onPressed: _pending ? null : _pick,
              child: Text(
                _key == null ? 'Выбрать файл ключа' : 'Ключ выбран — заменить',
              ),
            ),
            if (_message(OperationField.authentication) case final message?)
              DeckNotice(message: message, tone: DeckTone.error),
            CheckboxListTile(
              title: Text(
                _mobile
                    ? 'Указать парольную фразу для проверки ключа'
                    : 'Указать passphrase для проверки ключа',
              ),
              value: _encryptedPhrase,
              onChanged: _pending
                  ? null
                  : (v) => setState(() {
                      _encryptedPhrase = v!;
                      _passphrase.clear();
                      _changed('');
                    }),
            ),
            if (_encryptedPhrase)
              DeckTextField(
                label: _mobile ? 'Парольная фраза' : 'Passphrase',
                secret: true,
                controller: _passphrase,
                focusNode: _node(OperationField.passphrase),
                error: _message(OperationField.passphrase),
                enabled: !_pending,
                onChanged: _changed,
              ),
            Text(
              _mobile
                  ? 'Парольная фраза нужна для проверки ключа. При подключении введите её снова.'
                  : 'Passphrase используется только для проверки. При подключении она будет запрошена снова.',
            ),
          ],
        ],
        if (_error != null &&
            !(_mobile &&
                (_target == OperationField.authentication &&
                        (_replace || widget.profile == null) ||
                    _target == OperationField.passphrase && _encryptedPhrase ||
                    const {
                      OperationField.host,
                      OperationField.username,
                      OperationField.displayName,
                      OperationField.port,
                    }.contains(_target))))
          DeckNotice(
            key: _notice,
            title: 'Не удалось сохранить',
            message: OperationPresentation.of(_error!).message,
            nextStep: OperationPresentation.of(_error!).nextStep,
            tone: DeckTone.error,
          ),
      ],
    );
    final actions = <Widget>[
      DeckButton(
        onPressed: _pending ? null : _cancel,
        child: const Text('Отмена'),
      ),
      DeckButton(
        onPressed: _pending ? null : _save,
        pending: _pending,
        kind: DeckButtonKind.primary,
        child: const Text('Сохранить'),
      ),
    ];
    return PopScope<ProfileSaveOutcome>(
      canPop: !_mobile && !_pending,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _mobile) _cancel();
      },
      child: _mobile
          ? Dialog.fullscreen(
              child: Scaffold(
                appBar: AppBar(
                  automaticallyImplyLeading: false,
                  title: Text(title),
                ),
                body: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: SingleChildScrollView(
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            child: form,
                          ),
                        ),
                        MobileEditorActions(
                          onCancel: _cancel,
                          onSave: _save,
                          saveLabel: 'Сохранить',
                          pending: _pending,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : DeckDialogLayout(title: title, child: form, actions: actions),
    );
  }

  @override
  void dispose() {
    _request?.cancel();
    for (final node in _focus.values) {
      node.dispose();
    }
    _clearKey();
    for (final c in [_name, _host, _port, _user, _password, _passphrase]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }
}
