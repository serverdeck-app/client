part of 'catalog_owner.dart';

typedef _ImportSnapshot = ({
  CatalogSnapshot snapshot,
  Set<(String, int, String)> existing,
});

enum RowState {
  ready('Готово'),
  invalid('Ошибка'),
  duplicate('Дубликат'),
  missing('Нужны данные');

  const RowState(this.label);
  final String label;
}

final class ImportRow {
  const ImportRow(
    this.source,
    this.state,
    this.username,
    this.port,
    this.defaults,
    this.reason,
  );
  final ImportCandidate source;
  final RowState state;
  final String? username;
  final int? port;
  final CatalogDefaults defaults;
  final String? reason;

  int get index => source.sourceIndex;
  String get address {
    final host = source.host.contains(':') && !source.host.startsWith('[')
        ? '[${source.host}]'
        : source.host;
    return '${username ?? '…'}@$host:${port ?? '…'}';
  }

  ImportTarget get target => (
    sourceIndex: index,
    displayName: source.displayName,
    host: source.host,
    port: port!,
    username: username!,
  );
}

final class ImportPlan {
  ImportPlan._(
    Iterable<ImportRow> selected,
    this.method,
    this.groupId,
    Set<String> tags,
    CatalogSnapshot snapshot,
  ) : rows = List.unmodifiable(selected),
      tagIds = Set.unmodifiable(tags),
      _request = snapshot.request();
  final List<ImportRow> rows;
  final AuthKind method;
  final String? groupId;
  final Set<String> tagIds;
  final CatalogRequest _request;
  final _cancel = WorkCancellation();
  void _invalidate() {
    _request.cancel();
    _cancel.cancel();
  }
}

/// One active desktop dialog. The profile owner is the only database writer.
/// Secret fields live exclusively in the confirmation form and its one attempt.
final class ImportController extends ChangeNotifier {
  ImportController._(
    this._owner,
    this._actor,
    this._port,
    this._input,
    this._release,
  ) {
    _changes = _owner._profiles.repository.domainChanges.listen(
      (_) => _observe(),
    );
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _observe());
  }

  final CatalogOwner _owner;
  final Actor _actor;
  final PlatformCatalogImportPort _port;
  final VoidCallback? _release;
  late final StreamSubscription<void> _changes;
  late final Timer _clock;
  _ImportSnapshot _input;
  CatalogSnapshot get snapshot => _input.snapshot;
  bool get supportsPutty => _port.supportsPutty;
  WorkCancellation? _reading;
  WorkCancellation? _keyPicker;
  int _sourceGeneration = 0;
  int get sourceGeneration => _sourceGeneration;
  ImportPlan? _active;
  List<ImportCandidate> _source = const [];
  List<ImportRow> _rows = const [];
  List<ImportRow> get rows => _rows;
  ImportPlan? _plan;
  ImportPlan? get plan => _plan;
  final _selected = <int>{};
  Set<int> get selected => Set.unmodifiable(_selected);
  Map<int, String> _imported = const {};
  Map<int, String> get imported => _imported;
  String? _group;
  Set<String> _tags = const {};
  String? get groupId => _group;
  Set<String> get tagIds => _tags;
  String _user = '', _portText = '';
  final _overrides = <int, ({String username, String port})>{};
  String? get defaultUser => _user.isEmpty ? null : _user;
  String? get defaultPort => _portText.isEmpty ? null : _portText;
  ({String username, String port}) overrideFor(int index) =>
      _overrides[index] ?? (username: '', port: '');
  bool _closed = false, _observing = false, _stale = false;
  bool get stale => _stale;
  bool get closed => _closed;
  bool get busy => _reading != null || _active != null;
  bool get canConfirm =>
      !busy &&
      !_stale &&
      !_closed &&
      _selected.isNotEmpty &&
      _selected.length <= capacity;
  int get capacity => (1000 - snapshot.profileRevisions.length).clamp(0, 32);
  String? _message;
  String? failureCode;
  String? get message => _message;
  bool get _editable => !_closed && !busy && !_stale;

  void _notify() {
    if (!_closed) notifyListeners();
  }

  void _observe() {
    if (_observing || _closed || busy || _stale) return;
    _observing = true;
    final initial = snapshot;
    _owner._track(() async {
      try {
        final next = await _owner._importSnapshot(_actor);
        if (!_closed &&
            !busy &&
            identical(initial, snapshot) &&
            !snapshot.sameVersion(next.snapshot)) {
          _invalidate(
            'Состав каталога изменился. Обновите список перед продолжением.',
          );
        }
      } catch (_) {
        if (!_closed && !busy && identical(initial, snapshot))
          _invalidate('Не удалось проверить актуальность каталога.');
      } finally {
        _observing = false;
      }
    }());
  }

  void _invalidate(String message) {
    _stale = true;
    _plan?._invalidate();
    _plan = null;
    _selected.clear();
    _message = message;
    _notify();
  }

  void _reset() {
    failureCode = null;
    _sourceGeneration++;
    _source = const [];
    _rows = const [];
    _group = null;
    _tags = const {};
    _user = _portText = '';
    _overrides.clear();
    _selected.clear();
    _imported = const {};
    _message = null;
    _plan?._invalidate();
    _plan = null;
  }

  void _retain(Future<void> done) {
    final release = _owner._profiles.updateActivity?.begin(UpdateBlocker.data);
    unawaited(_owner._track(done.whenComplete(() => release?.call())));
  }

  Future<Uint8List?> pickKey(ImportPlan expected) async {
    final picker = _port;
    if (!_editable ||
        _keyPicker != null ||
        !identical(expected, _plan) ||
        expected.method != AuthKind.privateKey ||
        picker is! PlatformImportKeyPort)
      throw _conflict;
    final work = _keyPicker = WorkCancellation(trackCleanup: _retain);
    final detach = expected._cancel.listen(work.cancel);
    final released = Completer<void>();
    _retain(released.future);
    try {
      final bytes = await (picker as PlatformImportKeyPort).pickImportKey(work);
      if (work.isCancelled || !identical(expected, _plan) || !_editable) {
        bytes?.fillRange(0, bytes.length, 0);
        return null;
      }
      return bytes;
    } finally {
      detach();
      _keyPicker = null;
      released.complete();
    }
  }

  Future<void> load(CatalogImportSource source) {
    if (_closed || _active != null) return Future.value();
    _reading?.cancel();
    _reset();
    final work = _reading = WorkCancellation(trackCleanup: _retain);
    _notify();
    return _owner._track(() async {
      try {
        final candidates = await readImportCandidates(_port, source, work);
        if (work.isCancelled) return;
        final fresh = await _owner._importSnapshot(_actor);
        if (work.isCancelled) return;
        final same = snapshot.sameVersion(fresh.snapshot);
        _input = fresh;
        _stale = false;
        if (!same) {
          failureCode = 'CONFLICT';
          _message =
              'Сменился аккаунт или состав каталога. Выберите источник заново.';
        } else if (candidates == null) {
          _message = 'Отменено';
        } else {
          _source = candidates;
          if (candidates.isEmpty) {
            failureCode = 'IMPORT_EMPTY';
            _message =
                'Серверов не найдено. Проверьте источник и повторите выбор.';
          }
          _recompute();
        }
      } on ImportFailure catch (e) {
        if (!work.isCancelled) {
          failureCode = switch (e.reason) {
            ImportFailureKind.read => 'IMPORT_READ',
            ImportFailureKind.unsupported => 'UNSUPPORTED',
            ImportFailureKind.timeout => 'TIMEOUT',
            ImportFailureKind.bytes ||
            ImportFailureKind.rows ||
            ImportFailureKind.lineBytes => 'RESOURCE_EXHAUSTED',
            _ => 'IMPORT_FORMAT',
          };
          _message = e.message;
        }
      } catch (_) {
        if (!work.isCancelled)
          _message = 'Не удалось прочитать данные. Повторите выбор.';
        if (!work.isCancelled) failureCode = 'IMPORT_READ';
      } finally {
        if (identical(_reading, work)) {
          _reading = null;
          _notify();
        }
      }
    }());
  }

  Future<void> refresh() {
    if (_closed || busy) return Future.value();
    _plan?._invalidate();
    _plan = null;
    _selected.clear();
    final work = _reading = WorkCancellation();
    _notify();
    return _owner._track(() async {
      try {
        final fresh = await _owner._importSnapshot(_actor);
        if (work.isCancelled) return;
        _accept(fresh);
      } catch (_) {
        if (!work.isCancelled) _invalidate('Не удалось обновить каталог.');
      } finally {
        if (identical(_reading, work)) {
          _reading = null;
          _notify();
        }
      }
    }());
  }

  void _accept(_ImportSnapshot next) {
    final same = snapshot.sameAccount(next.snapshot);
    if (!same) _reset();
    _input = next;
    _stale = false;
    if (!snapshot.catalog.groups.containsKey(_group)) _group = null;
    _tags = _tags.intersection(snapshot.catalog.tags.keys.toSet());
    _selected.clear();
    _message = same
        ? 'Проверьте обновлённый список.'
        : 'Сменился аккаунт. Выберите источник заново.';
    _recompute();
  }

  void _recompute() {
    final destinations = {..._input.existing};
    final list = <ImportRow>[];
    for (final candidate in _source) {
      final local = overrideFor(candidate.sourceIndex);
      final rawPort = local.port.isEmpty ? _portText : local.port;
      final user = local.username.isEmpty ? _user : local.username;
      final setPort = candidate.port == null && rawPort.isNotEmpty;
      final port = setPort && RegExp(r'^[0-9]{1,5}$').hasMatch(rawPort)
          ? int.tryParse(rawPort)
          : null;
      final defaults = snapshot.catalog.resolve(
        groupId: _group,
        username: candidate.username == null && user.isNotEmpty ? user : null,
        port: port,
        importedPort: candidate.port,
        importedUsername: candidate.username,
      );
      bool rejected(ImportField field) =>
          candidate.errors.any((issue) => issue.field == field);
      final name = rejected(ImportField.username) ? null : defaults.username;
      final number = rejected(ImportField.port)
          ? null
          : setPort
          ? port
          : defaults.port;
      var state = RowState.ready;
      String? reason;
      if (candidate.errors.isNotEmpty) {
        state = RowState.invalid;
        reason = candidate.errors.map((e) => e.message).join(' ');
      } else if (number == null || number < 1 || number > 65535) {
        state = RowState.missing;
        reason = 'Укажите порт от 1 до 65535.';
      } else if (name == null) {
        state = RowState.missing;
        reason = 'Нужно указать пользователя.';
      } else {
        try {
          validateUsername(name);
          if (!destinations.add((candidate.normalizedHost, number, name))) {
            state = RowState.duplicate;
            reason = 'Этот адрес, порт и пользователь уже есть в списке.';
          }
        } on OperationFailure {
          state = RowState.missing;
          reason = 'Проверьте имя пользователя.';
        }
      }
      list.add(ImportRow(candidate, state, name, number, defaults, reason));
    }
    _rows = List.unmodifiable(list);
    final old = _selected.length;
    _selected.retainAll(
      list.where((r) => r.state == RowState.ready).map((r) => r.index),
    );
    if (old != _selected.length)
      _message = 'Некоторые строки больше недоступны и сняты с выбора.';
  }

  void _edit(void Function() update) {
    if (!_editable) return;
    _plan?._invalidate();
    _plan = null;
    _message = null;
    update();
    _recompute();
    _notify();
  }

  void place(String? group, Set<String> tags) => _edit(() {
    if (group != null && !snapshot.catalog.groups.containsKey(group) ||
        tags.length > 16 ||
        !tags.every(snapshot.catalog.tags.containsKey))
      throw _invalid;
    _group = group;
    _tags = Set.unmodifiable(tags);
  });
  void editDefaults({required String username, required String port}) =>
      _edit(() {
        _user = username;
        _portText = port;
      });
  void editRow(int index, {required String username, required String port}) =>
      _edit(() {
        _overrides[index] = (username: username, port: port);
      });
  void select(int index, bool checked) => _edit(() {
    if (!checked) {
      _selected.remove(index);
      return;
    }
    if (_selected.length >= capacity) {
      _message =
          'Лимит этой партии — $capacity. Остальные серверы можно выбрать после сохранения при наличии места.';
      return;
    }
    if (_rows.any((r) => r.index == index && r.state == RowState.ready))
      _selected.add(index);
  });
  void selectBatch() => _edit(() {
    _selected.clear();
    _selected.addAll(
      _rows
          .where((r) => r.state == RowState.ready)
          .take(capacity)
          .map((r) => r.index),
    );
  });
  void clearSelection() => _edit(_selected.clear);
  void confirmation(AuthKind method) {
    if (!canConfirm) return;
    _plan?._invalidate();
    _message = null;
    _imported = const {};
    lastRequest = null;
    failureCode = null;
    _plan = ImportPlan._(
      _rows.where((r) => _selected.contains(r.index)),
      method,
      _group,
      _tags,
      snapshot,
    );
    _notify();
  }

  void abort() => _reject('Отменено', null);

  void rejectInput(
    String message, {
    FailureCode code = FailureCode.invalidArgument,
  }) => _reject(message, code.wire);

  void _reject(String message, String? code) {
    failureCode = code;
    _reading?.cancel();
    _reading = null;
    _active?._invalidate();
    _plan?._invalidate();
    _plan = null;
    _message = message;
    _notify();
  }

  String? _creationId;
  bool get creating => _creationId != null;
  bool get agentRequest => _actor is McpActor;
  bool Function()? admitted;
  CatalogRequest? lastRequest;
  Completer<void>? _settled;
  Future<void> settleConfirmation() async {
    final pending = _settled;
    if (pending == null) return;
    if (lastRequest?.committed == null && !_closed) abort();
    await pending.future;
  }

  void prepareCreation(
    String id,
    ImportCandidate candidate,
    String? group,
    Set<String> tags,
  ) {
    if (_actor is! McpActor ||
        !_editable ||
        _source.isNotEmpty ||
        capacity == 0)
      throw _conflict;
    place(group, tags);
    _creationId = id;
    final fields = snapshot.catalog.resolve(
      groupId: group,
      username: candidate.username,
      port: candidate.port,
    );
    _rows = [
      ImportRow(
        candidate,
        RowState.ready,
        fields.username,
        fields.port,
        fields,
        null,
      ),
    ];
    _selected.add(candidate.sourceIndex);
    confirmation(AuthKind.password);
  }

  Future<Map<int, String>> _create(
    String id,
    ImportPlan plan,
    AuthenticationInput input,
  ) async {
    final row = plan.rows.single.target;
    final result = await _owner.createWithAssignment(
      _actor,
      ProfileDraft(
        displayName: row.displayName,
        host: row.host,
        username: row.username,
        port: row.port,
        authentication: input,
      ),
      mutationId: id,
      request: plan._request,
      groupId: plan.groupId,
      tagIds: plan.tagIds,
    );
    if (!result.ok) {
      if (plan._request.committed != null) throw const ImportUnconfirmed();
      throw result.error!;
    }
    return {row.sourceIndex: result.value!.entityId};
  }

  Future<void> commit(AuthenticationInput input) {
    final plan = _plan;
    if (plan == null ||
        _keyPicker != null ||
        !canConfirm ||
        (input is PrivateKeyInput) != (plan.method == AuthKind.privateKey)) {
      input.dispose();
      if (plan != null && !busy) abort();
      return Future.value();
    }
    lastRequest = plan._request..admitted = admitted;
    final settled = _settled = Completer<void>();
    _active = plan;
    _plan = null;
    _imported = const {};
    _message = null;
    _notify();
    return _owner._track(() async {
      try {
        final ids = _creationId != null
            ? await _create(_creationId!, plan, input)
            : await _owner._profiles.importProfiles(
                _actor,
                plan._request,
                plan.rows.map((r) => r.target).toList(),
                input,
                groupId: plan.groupId,
                tagIds: plan.tagIds,
                signal: plan._cancel,
              );
        if (_closed) return;
        _imported = ids;
        if (_actor is McpActor) {
          _source = _source
              .where((row) => !ids.containsKey(row.sourceIndex))
              .toList();
        }
        _selected.clear();
        final fresh = await _owner._importSnapshot(_actor);
        if (_closed) return;
        if (!snapshot.sameAccount(fresh.snapshot)) {
          _accept(fresh);
          return;
        }
        _accept(fresh);
        _message = creating
            ? 'Сервер добавлен.'
            : 'Добавлено серверов: ${ids.length}. Для автоматического подключения войдите вручную.';
      } on WorkCancelled {
        if (!_closed) _message = 'Отменено';
      } on ImportUnconfirmed {
        failureCode = 'IMPORT_UNCONFIRMED';
        if (!_closed)
          _invalidate(
            'Не удалось подтвердить результат записи. Обновите список и проверьте сохранённые профили перед повтором.',
          );
      } on OperationFailure catch (e) {
        if (_closed) return;
        failureCode = e.code.wire;
        if (_imported.isNotEmpty) {
          _invalidate('Партия сохранена. Обновите каталог.');
        } else {
          switch (e.code) {
            case FailureCode.conflict:
              _invalidate(
                'Каталог или подтверждение изменились. Обновите список перед новой попыткой.',
              );
            case FailureCode.storageUnavailable:
              _invalidate(
                'Локальное хранилище недоступно. Проверьте доступ и обновите список.',
              );
            case FailureCode.authRequired:
            case FailureCode.accessRevoked:
              _invalidate('Доступ к каталогу закрыт. Откройте импорт заново.');
            case FailureCode.shuttingDown:
              _invalidate(
                'Приложение завершает работу. Повторите импорт после запуска.',
              );
            case FailureCode.protectionUnavailable:
              _message = 'Не удалось защитить учётные данные. Проверьте доступ к системному хранилищу секретов. Партия не сохранена.';
            case FailureCode.resourceExhausted:
              _message = 'Достигнут лимит профилей или объёма каталога. Уменьшите партию или число назначений.';
            case FailureCode.passphraseInvalid:
            case FailureCode.passphraseRequired:
              _message = 'Для проверки ключа нужна правильная парольная фраза. Повторите выбор ключа и ввод фразы.';
            default:
              final hint = OperationPresentation.of(e);
              _message = '${hint.message} ${hint.nextStep}';
          }
        }
      } catch (_) {
        if (!_closed)
          _invalidate('Не удалось подтвердить результат. Обновите каталог.');
        failureCode = 'IMPORT_UNCONFIRMED';
      } finally {
        input.dispose();
        _active = null;
        _settled = null;
        settled.complete();
        _notify();
      }
    }());
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _clock.cancel();
    unawaited(_changes.cancel());
    _reading?.cancel();
    _active?._invalidate();
    _reset();
    _owner._current = null;
    _release?.call();
    notifyListeners();
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}
