import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/actor.dart';
import '../domain/models.dart';
import '../files/path_rules.dart';
import '../files/sftp_port.dart';
import '../operations/operation_store.dart' show OperationException;
import '../runtime/mobile_editor_actions.dart';
import '../domain/error_presentation.dart';
import '../ui/deck_components.dart';
import '../journals/journal_models.dart';
import '../runtime/update_activity.dart';
import '../runtime/update_activity_scope.dart';
import 'software_models.dart';
import 'software_owner.dart';
import 'software_analysis.dart';
import 'update_prompt.dart';

/// A null target is stale. An unchanged, disconnected profile has no session
/// and may still open Files to explain how to connect.
typedef ConfigNavigation = ({
  ({int profileRevision, String? sessionId, int filesGeneration})? Function()
  current,
  ValueChanged<ConfigLink> open,
});

/// C02/C03/C04/C05/C06/C07/C08/C09/C10/C11/C12/C13/C16/C18/C19/C20/C28.
/// Shell navigation delegates to the existing C26 owner; no commands are generated.
class SoftwareView extends StatefulWidget {
  const SoftwareView({
    super.key,
    required this.owner,
    required this.actor,
    required this.profile,
    required this.newId,
    this.onConsole,
    this.onLogs,
    this.onConfig,
    this.initialSoftwareId,
    this.copyText,
    this.mobilePage,
  });

  /// The server owner supplies navigation and the root SSH header.
  final Widget Function(
    Widget body,
    Object page,
    VoidCallback? back,
    Widget? footer,
  )?
  mobilePage;
  final SoftwareOwner owner;
  final UiActor actor;
  final ProfileView profile;
  final String Function() newId;
  final VoidCallback? onConsole;
  final ValueChanged<String>? onLogs;
  final ConfigNavigation? onConfig;
  final String? initialSoftwareId;
  final Future<void> Function(String)? copyText;
  @override
  State<SoftwareView> createState() => _SoftwareViewState();
}

class _SoftwareViewState extends State<SoftwareView> {
  final _search = TextEditingController(),
      _request = TextEditingController(),
      _summary = TextEditingController();
  final _fields = {
    for (final key in [
      'name',
      'version',
      'service',
      'dataPaths',
      'configPaths',
      'updateInstructions',
    ])
      key: TextEditingController(),
  };
  bool get _mobile => widget.mobilePage != null;
  Map<String, String> _initial = {};
  final _focus = <String, FocusNode>{};
  String? _invalidField, _fieldError;
  bool get _dirty => _form
      ? _fields.entries.any((e) => e.value.text != _initial[e.key])
      : _note
      ? _action != 'other' || _outcome != 'unknown' || _summary.text.isNotEmpty
      : _analysis && _request.text.isNotEmpty;
  void _invalid(String key, String message) {
    setState(() {
      _invalidField = key;
      _fieldError = message;
      _actionError = null;
    });
    _focus[key]?.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _invalidField != key) return;
      final target = _focus[key]?.context;
      if (target != null) Scrollable.ensureVisible(target, alignment: .4);
    });
  }

  void _edited(String key) {
    if (_invalidField == key) setState(() => _invalidField = null);
  }

  SoftwarePage? _cards, _history;
  OperationFailure? _loadError, _actionError;
  final _cardCursors = <String?>[null], _historyCursors = <String?>[null];
  String? _selectedSoftwareId;
  int _selectionGeneration = 0;
  String? _returnId;
  SoftwareCardView? _returnedCard;
  // A return from Files may point past the first page. Keep those details
  // independent of the loaded list, its cursor and its search results.
  Iterable<SoftwareCardView> get _currentCards => _returnedCard != null
      ? [_returnedCard!]
      : _cards?.items.whereType<SoftwareCardView>() ?? const [];
  final _expandedEvents = <String>{};
  int _cardPage = 0, _historyPage = 0, _epoch = 0, _loadId = 0;
  String _query = '', _action = 'other', _outcome = 'unknown';
  String? _editing,
      _historySoftwareId,
      _historyName,
      _cardMutationId,
      _noteMutationId;
  int? _expectedRevision;
  int _editorGeneration = 0;
  (DialogRoute<bool>, NavigatorState)? _prompt;
  bool _showHistory = false;
  bool _loading = true,
      _pending = false,
      _form = false,
      _note = false,
      _analysis = false,
      _copied = false,
      _editConflict = false;
  UpdateActivity? _updateActivity;
  VoidCallback? _releaseDraft;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final activity = UpdateActivityScope.of(context);
    if (_updateActivity != activity) {
      _releaseDraft?.call();
      _releaseDraft = null;
      _updateActivity = activity;
      _syncDraft();
    }
  }

  void _syncDraft() {
    if (_form || _note || _analysis) {
      _releaseDraft ??= _updateActivity?.begin(UpdateBlocker.dialog);
    } else {
      _releaseDraft?.call();
      _releaseDraft = null;
    }
  }

  void _setDraftState(VoidCallback change) {
    setState(change);
    _syncDraft();
  }

  @override
  void initState() {
    super.initState();
    _returnId = widget.initialSoftwareId;
    widget.owner.addListener(_changed);
    unawaited(_load());
  }

  void _changed() {
    if (mounted) unawaited(_load(reset: true));
  }

  bool _current(int epoch) => mounted && epoch == _epoch;
  @override
  void didUpdateWidget(covariant SoftwareView old) {
    super.didUpdateWidget(old);
    if (old.owner != widget.owner ||
        old.profile.profileId != widget.profile.profileId ||
        old.profile.endpointId != widget.profile.endpointId ||
        old.profile.connectionRevision != widget.profile.connectionRevision) {
      old.owner.removeListener(_changed);
      widget.owner.addListener(_changed);
      _epoch++;
      _showHistory = false;
      _closePrompt();
      _form = false;
      _clearNote();
      _analysis = false;
      _syncDraft();
      _pending = false;
      _editing = null;
      _initial = {};
      _historySoftwareId = null;
      _historyName = null;
      _cardMutationId = null;
      _cards = null;
      _history = null;
      _resetExpansion();
      _resetEventExpansion();
      _actionError = null;
      _query = '';
      _search.clear();
      _request.clear();
      for (final c in _fields.values) {
        c.clear();
      }
      unawaited(_load(reset: true));
    }
  }

  @override
  void dispose() {
    _releaseDraft?.call();
    _epoch++;
    _closePrompt();
    widget.owner.removeListener(_changed);
    for (final node in _focus.values) {
      node.dispose();
    }
    _search.dispose();
    _request.dispose();
    _summary.dispose();
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      if (_cardPage != 0) _resetExpansion();
      if (_historyPage != 0) _resetEventExpansion();
      _cardPage = 0;
      _historyPage = 0;
      _cardCursors
        ..clear()
        ..add(null);
      _historyCursors
        ..clear()
        ..add(null);
    }
    final epoch = _epoch,
        load = ++_loadId,
        owner = widget.owner,
        profile = widget.profile.profileId,
        actor = widget.actor;
    final cardCursor = _cardCursors[_cardPage],
        historyCursor = _historyCursors[_historyPage],
        filter = _historySoftwareId,
        returnId = _returnId;
    if (mounted) setState(() => _loading = true);
    final values = await Future.wait([
      owner.list(actor, profile, cursor: cardCursor),
      owner.history(actor, profile, softwareId: filter, cursor: historyCursor),
      if (returnId != null) owner.get(actor, returnId),
    ]);
    if (!_current(epoch) || load != _loadId) return;
    setState(() {
      _loading = false;
      _loadError = values[0].error ?? values[1].error;
      if (returnId != null && _returnId == returnId) {
        final result = values[2];
        final card = result.value?.software as SoftwareCardView?;
        if (card != null &&
            card.profileId == profile &&
            card.softwareId == returnId) {
          _returnedCard = card;
          _selectedSoftwareId = returnId;
        } else {
          _resetExpansion();
          if (result.error?.code != FailureCode.softwareNotFound) {
            _loadError ??= result.error;
          }
        }
      }
      if (values[0].ok) {
        _cards = values[0].value!.software as SoftwarePage;
        if (!_currentCards.any(
          (card) => card.softwareId == _selectedSoftwareId,
        )) {
          _resetExpansion();
        }
      }
      if (values[1].ok) {
        _history = values[1].value!.software as SoftwarePage;
        final ids = _history!.items
            .whereType<SoftwareEventView>()
            .map((event) => event.eventId)
            .toSet();
        _expandedEvents.removeWhere((id) => !ids.contains(id));
      }
    });
  }

  void _start(SoftwareCardView? card) {
    _setDraftState(() {
      _editorGeneration++;
      _form = true;
      _editConflict = false;
      _actionError = null;
      _cardMutationId = null;
      _editing = card?.softwareId;
      _expectedRevision = card?.revision;
      final input = card?.card;
      _fields['name']!.text = input?.name ?? '';
      _fields['version']!.text = input?.version ?? '';
      _fields['service']!.text = input?.service ?? '';
      _fields['dataPaths']!.text = input?.dataPaths.join('\n') ?? '';
      _fields['configPaths']!.text = input?.configPaths.join('\n') ?? '';
      _fields['updateInstructions']!.text = input?.updateInstructions ?? '';
      _initial = _fields.map((k, c) => MapEntry(k, c.text));
      _invalidField = null;
    });
  }

  SoftwareCardInput _input() {
    String? optional(String field) =>
        _fields[field]!.text.trim().isEmpty ? null : _fields[field]!.text;
    List<String> paths(String field) =>
        SoftwareCardInput.parsePaths(_fields[field]!.text);
    return SoftwareCardInput(
      name: _fields['name']!.text,
      version: optional('version'),
      service: optional('service'),
      dataPaths: paths('dataPaths'),
      configPaths: paths('configPaths'),
      updateInstructions: optional('updateInstructions'),
    );
  }

  Future<void> _copyUpdateCheck(SoftwareCardView? card) async {
    final epoch = _epoch, owner = widget.owner, profile = widget.profile;
    final selected = _selectedSoftwareId;
    setState(() {
      _pending = true;
      _actionError = null;
    });
    try {
      final result = await owner.prepareUpdateCheck(
        widget.actor,
        profile.profileId,
        kind: card == null ? 'os' : 'software',
        softwareId: card?.softwareId,
      );
      if (!_current(epoch) ||
          owner != widget.owner ||
          profile.connectionRevision != widget.profile.connectionRevision ||
          (card != null && selected != _selectedSoftwareId))
        return;
      if (!result.ok) throw result.error!;
      final check = result.value!.software as SoftwareUpdateCheck;
      if (check.connectionRevision != profile.connectionRevision ||
          check.endpointId != profile.endpointId ||
          (card != null &&
              (check.card?.revision != card.revision ||
                  !_currentCards.any(
                    (c) =>
                        c.softwareId == card.softwareId &&
                        c.revision == card.revision,
                  )))) {
        throw const OperationFailure(FailureCode.conflict);
      }
      if (widget.copyText case final copy?) {
        await copy(check.prompt);
      } else {
        await Clipboard.setData(ClipboardData(text: check.prompt));
      }
      if (mounted && _current(epoch) && _mobile) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Задание скопировано')));
      }
    } on OperationFailure catch (error) {
      if (_current(epoch)) setState(() => _actionError = error);
    } catch (_) {
      if (_current(epoch))
        setState(
          () => _actionError = const OperationFailure(
            FailureCode.storageUnavailable,
          ),
        );
    } finally {
      if (_current(epoch)) setState(() => _pending = false);
    }
  }

  Future<void> _save() async {
    if (_mobile) {
      for (final entry in _fields.entries) {
        final message = SoftwareCardInput.fieldError(
          entry.key,
          entry.value.text,
        );
        if (message != null) {
          _invalid(entry.key, message);
          return;
        }
      }
    }
    final epoch = _epoch;
    try {
      final input = _input();
      setState(() {
        _pending = true;
        _actionError = null;
      });
      final result = await widget.owner.save(
        widget.actor,
        widget.profile.profileId,
        input,
        softwareId: _editing,
        expectedRevision: _expectedRevision,
        mutationId: _cardMutationId ??= widget.newId(),
      );
      if (!_current(epoch)) return;
      _setDraftState(() {
        _pending = false;
        _actionError = result.error;
        _editConflict = result.error?.code == FailureCode.conflict;
        if (result.ok) {
          _form = false;
          _cardMutationId = null;
        }
      });
    } on OperationFailure catch (error) {
      if (_current(epoch))
        setState(() {
          _pending = false;
          _actionError = error;
        });
    }
  }

  Future<void> _reread() async {
    final id = _editing;
    if (id == null || !_form || !_editConflict || _pending) return;
    final epoch = _epoch, generation = ++_editorGeneration;
    final result = await widget.owner.get(widget.actor, id);
    if (!_current(epoch) ||
        !_form ||
        generation != _editorGeneration ||
        _prompt != null)
      return;
    if (result.ok) {
      _start(result.value!.software as SoftwareCardView);
    } else {
      setState(() => _actionError = result.error);
    }
  }

  void _closePrompt() {
    final prompt = _prompt;
    _prompt = null;
    if (prompt == null) return;
    final (route, navigator) = prompt;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
    });
  }

  Future<bool?> _confirm(
    DialogRoute<bool> route,
    NavigatorState navigator,
  ) async {
    final prompt = (route, navigator);
    _prompt = prompt;
    final bool? confirmed;
    try {
      confirmed = await navigator.push(route);
    } finally {
      if (_prompt == prompt) _prompt = null;
    }
    return confirmed;
  }

  Future<void> _back() async {
    if (_pending || _prompt != null) return;
    if (_dirty) {
      final epoch = _epoch;
      final navigator = Navigator.of(context);
      final discard = await _confirm(
        DialogRoute<bool>(
          context: context,
          builder: (context) => DeckDialogLayout(
            title: 'Выйти без сохранения?',
            child: const Text('Введённые данные будут потеряны.'),
            actions: [
              DeckButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Продолжить ввод'),
              ),
              DeckButton(
                kind: DeckButtonKind.danger,
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Выйти без сохранения'),
              ),
            ],
          ),
        ),
        navigator,
      );
      if (discard != true || !_current(epoch)) return;
    }
    _setDraftState(() {
      _actionError = null;
      if (_note) {
        _clearNote();
      } else if (_form) {
        _form = false;
        _invalidField = null;
      } else if (_analysis) {
        _analysis = false;
        _request.clear();
      } else if (_showHistory) {
        _showHistory = false;
      } else {
        _resetExpansion();
      }
    });
  }

  Future<void> _delete(SoftwareCardView card) async {
    if (_prompt != null || _pending) return;
    final epoch = _epoch;
    final profile = widget.profile;
    final navigator = Navigator.of(context);
    final route = DialogRoute<bool>(
      context: context,
      builder: (context) => DeckDialogLayout(
        title: 'Удалить карточку «${card.card.name}»?',
        child: Text(
          'Сервер: ${profile.displayName}. '
          'ПО на сервере и история карточки сохранятся.',
        ),
        actions: [
          DeckButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отмена'),
          ),
          DeckButton(
            kind: DeckButtonKind.danger,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Удалить карточку'),
          ),
        ],
      ),
    );
    final confirmed = await _confirm(route, navigator);
    if (confirmed != true ||
        !_current(epoch) ||
        _pending ||
        _selectedSoftwareId != card.softwareId)
      return;
    final stillCurrent =
        !_loading &&
        _currentCards.any(
          (item) =>
              item.softwareId == card.softwareId &&
              item.revision == card.revision,
        );
    if (!stillCurrent) {
      setState(
        () => _actionError = const OperationFailure(FailureCode.conflict),
      );
      return;
    }
    setState(() {
      _pending = true;
      _actionError = null;
    });
    final result = await widget.owner.delete(
      widget.actor,
      widget.profile.profileId,
      card.softwareId,
      expectedRevision: card.revision,
      expectedConnectionRevision: profile.connectionRevision,
      mutationId: widget.newId(),
    );
    if (!_current(epoch)) return;
    _setDraftState(() {
      _pending = false;
      _actionError = result.error;
      if (result.ok && _editing == card.softwareId) _form = false;
    });
  }

  void _clearNote() {
    _invalidField = null;
    _note = false;
    _action = 'other';
    _outcome = 'unknown';
    _summary.clear();
    _noteMutationId = null;
  }

  Future<void> _addNote() async {
    final epoch = _epoch;
    try {
      final note = SoftwareNoteInput(
        action: _action,
        summary: _summary.text,
        outcome: _outcome,
      );
      setState(() {
        _pending = true;
        _actionError = null;
      });
      final result = await widget.owner.addNote(
        widget.actor,
        widget.profile.profileId,
        note,
        softwareId: _historySoftwareId,
        mutationId: _noteMutationId ??= widget.newId(),
      );
      if (!_current(epoch)) return;
      _setDraftState(() {
        _pending = false;
        _actionError = result.error;
        if (result.ok) {
          _clearNote();
        }
      });
    } on OperationFailure catch (error) {
      if (!_current(epoch)) return;
      if (_mobile && error.code == FailureCode.invalidArgument && !_pending) {
        _invalid('summary', 'Введите сообщение до 2048 байт');
        return;
      }
      setState(() {
        _pending = false;
        _actionError = error;
      });
    }
  }

  void _historyFor(SoftwareCardView? card) {
    if (_note || _pending) return;
    _setDraftState(() {
      _showHistory = true;
      if (_historySoftwareId != card?.softwareId || _historyPage != 0) {
        _resetEventExpansion();
        _history = null;
      }
      _historySoftwareId = card?.softwareId;
      _historyName = card?.card.name;
      _historyPage = 0;
      _historyCursors
        ..clear()
        ..add(null);
    });
    unawaited(_load());
  }

  void _page(bool history, int page) {
    final cursors = history ? _historyCursors : _cardCursors,
        data = history ? _history : _cards;
    if (page == cursors.length) {
      if (data?.nextCursor == null) return;
      cursors.add(data!.nextCursor);
    }
    setState(() {
      if (history) {
        if (_historyPage != page) _resetEventExpansion();
        _historyPage = page;
      } else {
        if (_cardPage != page) _resetExpansion();
        _cardPage = page;
      }
    });
    unawaited(_load());
  }

  void _resetExpansion() {
    _selectionGeneration++;
    _selectedSoftwareId = null;
    _returnId = null;
    _returnedCard = null;
  }

  void _resetEventExpansion() {
    _expandedEvents.clear();
  }

  String? _utcTime(int millis) {
    try {
      return DateTime.fromMillisecondsSinceEpoch(
        millis,
        isUtc: true,
      ).toIso8601String();
    } on ArgumentError {
      return null;
    }
  }

  Widget _eventUtc(int millis) {
    final utc = _utcTime(millis);
    return DeckKeyValue(
      label: 'Время события UTC',
      value: utc ?? '$millis ms UTC',
      selectable: utc != null,
    );
  }

  Widget _timestamp(int millis) {
    try {
      final utc = DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DeckKeyValue(
            label: 'Изменено · местное время',
            value: _localTime(millis),
          ),
          DeckTimestamp(label: 'Изменено', value: utc),
          DeckCopyButton(label: 'Копировать UTC', value: utc.toIso8601String()),
        ],
      );
    } on ArgumentError {
      return DeckKeyValue(label: 'Изменено UTC', value: '$millis ms UTC');
    }
  }

  void _selectSoftware(String id) => setState(() {
    final closing = _selectedSoftwareId == id;
    _resetExpansion();
    if (!closing) _selectedSoftwareId = id;
  });

  Widget _softwareTable(List<SoftwareCardView> cards) => _mobile
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final row in cards)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: DeckListItem(
                  key: ValueKey('deck-row-${row.softwareId}'),
                  compact: true,
                  title: [
                    row.card.name,
                    if (row.card.version?.isNotEmpty == true) row.card.version!,
                  ].join(' · '),
                  description: row.card.service,
                  statusLabel: row.currentTarget ? null : 'Другой хост профиля',
                  trailing: const Icon(
                    Icons.chevron_right,
                    semanticLabel: 'Подробности',
                  ),
                  onTap: () => _selectSoftware(row.softwareId),
                ),
              ),
          ],
        )
      : DeckCollection<SoftwareCardView>(
          key: PageStorageKey((
            'software',
            widget.profile.profileId,
            widget.profile.connectionRevision,
            _cardPage,
          )),
          layout: DeckCollectionLayout.adaptive,
          fitContent: true,
          rows: cards,
          idOf: (card) => card.softwareId,
          selectedIds: {if (_selectedSoftwareId != null) _selectedSoftwareId!},
          columns: [
            DeckColumn(
              id: 'name',
              minimumWidth: 180,
              label: 'Название',
              value: (card) => card.card.name,
              builder: (context, card) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(card.card.name),
                  if (!card.currentTarget)
                    const DeckStatus(label: 'Другой хост профиля'),
                ],
              ),
            ),
            DeckColumn(
              id: 'version',
              label: 'Версия',
              value: (card) => card.card.version ?? 'Не указана',
            ),
            DeckColumn(
              id: 'service',
              minimumWidth: 160,
              label: 'Служба',
              value: (card) => card.card.service ?? 'Не указана',
            ),
          ],
          actions: (card) => [
            DeckButton(
              kind: DeckButtonKind.text,
              onPressed: () => _selectSoftware(card.softwareId),
              child: const Text('Подробности'),
            ),
            DeckButton(
              key: ValueKey('software-logs-${card.softwareId}'),
              kind: DeckButtonKind.text,
              onPressed: _logsReason(card) == null
                  ? () => widget.onLogs!(card.card.service!)
                  : null,
              disabledReason: _logsReason(card),
              child: const Text('Логи'),
            ),
          ],
        );

  String? _logsReason(SoftwareCardView card) {
    if (!card.currentTarget) return 'Карточка относится к другому хосту';
    if (_pending) return 'Операция выполняется';
    if (card.card.service == null || card.card.service!.isEmpty) {
      return 'Служба не указана';
    }
    try {
      validateJournalTarget(JournalKind.journal, card.card.service!);
    } on ArgumentError {
      return card.card.service!.startsWith('docker:')
          ? 'Только systemd'
          : 'Только .service';
    }
    return widget.onLogs == null ? 'Журналы недоступны' : null;
  }

  String? _configReason(ConfigLink link) {
    if (!validFilePath(link.path)) return 'Путь не поддерживается в «Файлах»';
    if (!link.matches(widget.profile, link.card)) {
      return 'Адрес или пользователь в карточке не совпадает с профилем';
    }
    if (_form || _analysis || _note) return 'Сначала закройте форму';
    if (_loadError != null) return 'Обновите список ПО';
    if (_loading || _pending) return 'Операция выполняется';
    return null;
  }

  Future<void> _openConfig(
    ConfigLink link,
    int selection,
    ConfigNavigation navigation,
  ) async {
    final id = link.card.softwareId;
    if (!mounted ||
        _selectionGeneration != selection ||
        _selectedSoftwareId != id ||
        _configReason(link) != null) {
      return;
    }
    final epoch = _epoch, target = navigation.current();
    if (target == null || target.profileRevision != widget.profile.revision) {
      setState(
        () => _actionError = const OperationFailure(FailureCode.conflict),
      );
      return;
    }
    setState(() {
      _pending = true;
      _actionError = null;
    });
    final result = await widget.owner.get(widget.actor, id);
    if (!_current(epoch)) return;
    setState(() => _pending = false);
    if (_selectionGeneration != selection || _selectedSoftwareId != id) return;
    final latest = result.value?.software as SoftwareCardView?;
    if (navigation.current() != target ||
        widget.profile.revision != target.profileRevision ||
        _configReason(link) != null ||
        !link.matches(widget.profile, latest)) {
      setState(() {
        _actionError =
            result.error ?? const OperationFailure(FailureCode.conflict);
      });
      return;
    }
    navigation.open(link);
  }

  Widget _configPath(ConfigLink link, int index) {
    final reason = _configReason(link);
    final selection = _selectionGeneration, navigation = widget.onConfig!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DeckKeyValue(label: 'Конфиги', value: link.path, selectable: true),
        DeckButton(
          key: ValueKey(('software-config', link.card.softwareId, index)),
          kind: DeckButtonKind.text,
          disabledReason: reason,
          onPressed: reason == null
              ? () => _openConfig(link, selection, navigation)
              : null,
          child: const Text('Открыть'),
        ),
      ],
    );
  }

  Widget _softwareDetails(SoftwareCardView card) => DeckSurface(
    key: ValueKey('software-details-${card.softwareId}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckSectionHeader(title: 'Подробности: ${card.card.name}'),
        DeckKeyValue(label: 'Название', value: card.card.name),
        DeckKeyValue(label: 'Версия', value: card.card.version ?? 'Не указана'),
        DeckKeyValue(
          label: 'Исходный хост',
          value: '${card.username}@${card.host}:${card.port}',
          selectable: true,
        ),
        DeckKeyValue(label: 'Служба', value: card.card.service ?? 'Не указана'),
        DeckKeyValue(
          label: 'Данные',
          value: card.card.dataPaths.isEmpty
              ? 'Нет сведений'
              : card.card.dataPaths.join('\n'),
          selectable: true,
        ),
        if (widget.onConfig == null || card.card.configPaths.isEmpty)
          DeckKeyValue(
            label: 'Конфиги',
            value: card.card.configPaths.isEmpty
                ? 'Нет сведений'
                : card.card.configPaths.join('\n'),
            selectable: true,
          )
        else
          for (final (index, path) in card.card.configPaths.indexed)
            _configPath(ConfigLink(card, path), index),
        DeckKeyValue(
          label: 'Инструкция проверки обновлений для ИИ',
          value: card.card.updateInstructions ?? 'Инструкция не указана',
          selectable: true,
        ),
        _timestamp(card.updatedAt),
        if (card.currentTarget && widget.owner.latestCheck != null)
          _LatestCheck(
            key: ValueKey((
              widget.owner,
              widget.actor,
              card.profileId,
              card.softwareId,
              card.revision,
            )),
            owner: widget.owner,
            actor: widget.actor,
            profile: card.profileId,
            card: card.softwareId,
            revision: card.revision,
          ),
        DeckActions(
          children: [
            DeckButton(
              onPressed: _pending || !card.currentTarget
                  ? null
                  : () => _start(card),
              disabledReason: !card.currentTarget
                  ? 'Карточка относится к другому хосту'
                  : null,
              child: const Text('Изменить карточку'),
            ),
            if (_mobile)
              PopupMenuButton<String>(
                tooltip: 'Действия карточки',
                enabled: !_pending,
                onSelected: (_) {
                  if (mounted &&
                      !_pending &&
                      _selectedSoftwareId == card.softwareId)
                    _delete(card);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Удалить карточку'),
                  ),
                ],
              )
            else
              DeckButton(
                onPressed: _pending ? null : () => _delete(card),
                child: const Text('Удалить карточку'),
              ),
            DeckButton(
              onPressed: _pending || _note ? null : () => _historyFor(card),
              disabledReason: _note ? 'Завершите сообщение в истории' : null,
              child: const Text('История карточки'),
            ),
            DeckButton(
              onPressed:
                  _pending ||
                      _loading ||
                      _loadError != null ||
                      !card.currentTarget
                  ? null
                  : () => _copyUpdateCheck(card),
              disabledReason: !card.currentTarget
                  ? 'Карточка относится к другому хосту'
                  : null,
              child: const Text('Скопировать задание проверки обновления'),
            ),
            if (!_mobile)
              DeckButton(
                key: ValueKey('software-console-${card.softwareId}'),
                onPressed: card.currentTarget ? widget.onConsole : null,
                disabledReason: card.currentTarget
                    ? null
                    : 'Карточка относится к другому хосту',
                child: const Text('Открыть консоль'),
              ),
          ],
        ),
        DeckButton(
          onPressed: _mobile
              ? (_pending ? null : _back)
              : () => setState(_resetExpansion),
          child: const Text('Закрыть подробности'),
        ),
      ],
    ),
  );
  String _localTime(int millis) {
    try {
      final time = DateTime.fromMillisecondsSinceEpoch(millis);
      final locale = MaterialLocalizations.of(context);
      return '${locale.formatCompactDate(time)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(time), alwaysUse24HourFormat: true)}';
    } on ArgumentError {
      return '$millis ms UTC';
    }
  }

  String _summaryText(SoftwareEventView event) =>
      _mobile && event.kind != 'note' && event.summary == event.kind
      ? _term(event.kind)
      : event.summary;
  String _eventPreview(String summary) {
    final normalized = summary.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.isEmpty) return 'Без текста';
    final points = normalized.runes;
    return points.length <= 160
        ? normalized
        : '${String.fromCharCodes(points.take(159))}…';
  }

  String _eventSource(SoftwareEventView event) =>
      event.actorKind == 'ui' ? 'Пользователь' : 'MCP: ${event.clientId}';

  String _eventTitle(SoftwareEventView event) =>
      '${switch (event.kind) {
        'created' => 'Карточка создана',
        'updated' => 'Карточка изменена',
        'deleted' => 'Карточка удалена',
        _ => 'Сообщение',
      }} · ${event.softwareName ?? 'Хост'}';

  void _toggleEvent(String id) => setState(() {
    if (!_expandedEvents.remove(id)) _expandedEvents.add(id);
  });

  String _term(String code) => !_mobile
      ? code
      : const {
              'install': 'Установка',
              'update': 'Обновление',
              'remove': 'Удаление',
              'configure': 'Настройка',
              'analyze': 'Анализ',
              'status': 'Проверка состояния',
              'other': 'Другое',
              'success': 'Успешно',
              'failed': 'Ошибка',
              'unknown': 'Неизвестно',
              'created': 'Создание',
              'updated': 'Изменение',
              'deleted': 'Удаление',
              'note': 'Сообщение',
            }[code] ??
            code;

  Widget _event(SoftwareEventView event) => Column(
    key: ValueKey('software-event-${event.eventId}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DeckListItem(
        compact: true,
        title: _eventTitle(event),
        description: _eventPreview(_summaryText(event)),
        statusLabel: _mobile
            ? [
                if (event.action != null) _term(event.action!),
                if (event.outcome != null) _term(event.outcome!),
                _localTime(event.createdAt),
              ].join(' · ')
            : '${_eventSource(event)} · ${_localTime(event.createdAt)}${event.outcome == null ? '' : ' · Сообщённый исход: ${_term(event.outcome!)}'}',
        selected: _expandedEvents.contains(event.eventId),
        onTap: () => _toggleEvent(event.eventId),
        trailing: MergeSemantics(
          child: Semantics(
            expanded: _expandedEvents.contains(event.eventId),
            child: DeckButton(
              onPressed: () => _toggleEvent(event.eventId),
              child: _mobile
                  ? Icon(
                      _expandedEvents.contains(event.eventId)
                          ? Icons.expand_less
                          : Icons.expand_more,
                      semanticLabel: 'Подробности события',
                    )
                  : const Text('Подробности события'),
            ),
          ),
        ),
      ),
      if (_expandedEvents.contains(event.eventId))
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DeckKeyValue(
              label: 'Событие',
              value: '${_term(event.kind)} · ${event.softwareName ?? 'Хост'}',
            ),
            DeckKeyValue(
              label: 'Цель',
              value: '${event.username}@${event.host}:${event.port}',
              selectable: true,
            ),
            if (event.action != null)
              DeckKeyValue(label: 'Действие', value: _term(event.action!)),
            if (event.outcome != null)
              DeckKeyValue(
                label: 'Сообщённый исход',
                value: _term(event.outcome!),
              ),
            if (event.changedFields.isNotEmpty)
              DeckKeyValue(
                label: 'Изменённые поля',
                value: event.changedFields.join(', '),
              ),
            DeckKeyValue(label: 'Источник', value: _eventSource(event)),
            DeckKeyValue(
              label: 'Местное время',
              value: _localTime(event.createdAt),
            ),
            _eventUtc(event.createdAt),
            DeckKeyValue(
              label: 'Сообщение',
              value: _summaryText(event),
              selectable: true,
            ),
          ],
        ),
    ],
  );

  Widget _formActions() => DeckActions(
    children: [
      DeckButton(
        onPressed: _pending || _editConflict ? null : _save,
        child: const Text('Сохранить карточку'),
      ),
      if (_editConflict)
        DeckButton(
          onPressed: _pending ? null : _reread,
          child: const Text('Перечитать карточку'),
        ),
      DeckButton(
        onPressed: _pending
            ? null
            : _mobile
            ? _back
            : () => _setDraftState(() => _form = false),
        child: const Text('Отмена'),
      ),
    ],
  );
  Widget _formWidget() => DeckFormSection(
    title: _editing == null ? 'Новая карточка ПО' : 'Изменение карточки ПО',
    description:
        'Локальный учёт. Сохранение карточки не выполняет команды на сервере.',
    children: [
      for (final entry in _fields.entries)
        DeckTextField(
          key: ValueKey('software-${entry.key}'),
          label: const {
            'name': 'Название ПО',
            'version': 'Версия',
            'service': 'Служба',
            'dataPaths': 'Данные — путь на строку',
            'configPaths': 'Конфиги — путь на строку',
            'updateInstructions': 'Инструкция проверки обновлений для ИИ',
          }[entry.key]!,
          controller: entry.value,
          error: _invalidField == entry.key ? _fieldError : null,
          focusNode: _mobile ? (_focus[entry.key] ??= FocusNode()) : null,
          enabled: !_pending,
          maxLines:
              entry.key.endsWith('Paths') || entry.key == 'updateInstructions'
              ? 3
              : 1,
          onChanged: (_) {
            _edited(entry.key);
            _editorGeneration++;
            _cardMutationId = null;
          },
        ),
      if (_editConflict)
        const DeckNotice(
          title: 'Карточка изменилась',
          message: 'Ввод сохранён. Перечитайте актуальную карточку перед новым сохранением.',
        ),
      if (_mobile && _editConflict)
        DeckButton(
          onPressed: _pending ? null : _reread,
          child: const Text('Перечитать карточку'),
        ),
      if (!_mobile) _formActions(),
    ],
  );
  Widget _noteActions() => DeckActions(
    children: [
      DeckButton(
        onPressed: _pending ? null : _addNote,
        child: const Text('Добавить сообщение'),
      ),
      DeckButton(
        onPressed: _pending
            ? null
            : _mobile
            ? _back
            : () => _setDraftState(() {
                _clearNote();
              }),
        child: const Text('Отменить сообщение'),
      ),
    ],
  );
  Widget _noteWidget() => DeckFormSection(
    title: 'Сообщение о работе',
    description: 'Исход сообщён автором и не проверяется автоматически.',
    children: [
      DropdownButtonFormField<String>(
        isExpanded: _mobile,
        initialValue: _action,
        decoration: const InputDecoration(labelText: 'Действие'),
        items: [
          for (final v in [
            'install',
            'update',
            'remove',
            'configure',
            'analyze',
            'status',
            'other',
          ])
            DropdownMenuItem(value: v, child: Text(_term(v))),
        ],
        onChanged: _pending
            ? null
            : (v) => setState(() {
                _action = v!;
                _noteMutationId = null;
              }),
      ),
      DropdownButtonFormField<String>(
        isExpanded: _mobile,
        initialValue: _outcome,
        decoration: const InputDecoration(labelText: 'Сообщённый исход'),
        items: [
          for (final v in ['success', 'failed', 'unknown'])
            DropdownMenuItem(value: v, child: Text(_term(v))),
        ],
        onChanged: _pending
            ? null
            : (v) => setState(() {
                _outcome = v!;
                _noteMutationId = null;
              }),
      ),
      DeckTextField(
        key: const ValueKey('software-note-summary'),
        label: 'Краткое сообщение',
        controller: _summary,
        error: _invalidField == 'summary' ? _fieldError : null,
        focusNode: _mobile ? (_focus['summary'] ??= FocusNode()) : null,
        maxLines: 3,
        enabled: !_pending,
        onChanged: (_) {
          _edited('summary');
          _noteMutationId = null;
        },
      ),
      if (!_mobile) _noteActions(),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final cards = _currentCards.toList();
    final visible = cards
        .where(
          (c) => [
            c.card.name,
            c.card.version ?? '',
            c.card.service ?? '',
            ...c.card.dataPaths,
            ...c.card.configPaths,
          ].any((v) => v.toLowerCase().contains(_query)),
        )
        .toList();
    final error = _actionError ?? _loadError;
    final canNote =
        _historySoftwareId == null ||
        cards.any((c) => c.softwareId == _historySoftwareId && c.currentTarget);
    final selected = visible
        .where((c) => c.softwareId == _selectedSoftwareId)
        .firstOrNull;
    final nested =
        _returnedCard != null ||
        _mobile && (_form || _analysis || _showHistory || selected != null);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_mobile && !nested)
          DeckActions(
            children: [
              DeckButton(
                kind: DeckButtonKind.primary,
                onPressed: _pending ? null : () => _start(null),
                child: const Text('Добавить ПО'),
              ),
              DeckButton(
                onPressed: _pending ? null : () => _historyFor(null),
                child: const Text('История'),
              ),
              PopupMenuButton<String>(
                tooltip: 'Действия с ПО',
                enabled: !_pending,
                onSelected: (action) {
                  if (_pending) return;
                  switch (action) {
                    case 'analysis':
                      _setDraftState(() {
                        _analysis = true;
                        _copied = false;
                      });
                    case 'updates':
                      if (!_loading && _loadError == null)
                        unawaited(_copyUpdateCheck(null));
                    case 'refresh':
                      if (!_loading) unawaited(_load(reset: true));
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'analysis',
                    child: Text('Подготовить задание для ИИ'),
                  ),
                  PopupMenuItem(
                    value: 'updates',
                    enabled: !_loading && _loadError == null,
                    child: const Text(
                      'Скопировать задание проверки обновлений ОС',
                    ),
                  ),
                  PopupMenuItem(
                    value: 'refresh',
                    enabled: !_loading,
                    child: const Text('Обновить список'),
                  ),
                ],
              ),
            ],
          )
        else if (!_mobile)
          DeckActions(
            children: [
              if (!_showHistory)
                DeckButton(
                  kind: DeckButtonKind.primary,
                  onPressed: _pending ? null : () => _start(null),
                  child: const Text('Добавить ПО'),
                ),
              DeckButton(
                onPressed: _pending
                    ? null
                    : () => setState(() => _showHistory = !_showHistory),
                child: Text(_showHistory ? 'К списку ПО' : 'История'),
              ),
              if (!_showHistory) ...[
                DeckButton(
                  onPressed: _pending
                      ? null
                      : () => _setDraftState(() {
                          _analysis = !_analysis;
                          _copied = false;
                        }),
                  child: Text(
                    _analysis
                        ? 'Скрыть задание для ИИ'
                        : 'Подготовить задание для ИИ',
                  ),
                ),
                DeckButton(
                  kind: DeckButtonKind.text,
                  onPressed: _pending || _loading || _loadError != null
                      ? null
                      : () => _copyUpdateCheck(null),
                  child: const Text(
                    'Скопировать задание проверки обновлений ОС',
                  ),
                ),
              ],
              DeckButton(
                kind: DeckButtonKind.text,
                onPressed: _loading ? null : () => _load(reset: true),
                child: const Text('Обновить список'),
              ),
            ],
          ),
        const SizedBox(height: 12),
        if (_loading) const DeckCollectionState(state: DeckDataState.loading),
        if (error != null)
          DeckNotice(
            title: OperationPresentation.of(error).message,
            message:
                'Перечитайте список или исправьте ввод и повторите действие.',
            tone: DeckTone.error,
            actions: _mobile && !_loading && _loadError != null
                ? [
                    DeckButton(
                      onPressed: () => _load(),
                      child: const Text('Обновить список'),
                    ),
                  ]
                : const [],
          ),
        if (!_showHistory) ...[
          if (_analysis)
            DeckFormSection(
              title: 'Задание внешнему ИИ',
              description: 'Скопируйте задание в ваш ИИ-клиент с доступом MCP.',
              children: [
                DeckTextField(
                  key: const ValueKey('software-analysis-request'),
                  label: 'Какое ПО искать',
                  controller: _request,
                  maxLines: 2,
                ),
                DeckButton(
                  onPressed: () async {
                    final epoch = _epoch,
                        text = softwareAnalysisPrompt(
                          widget.profile,
                          _request.text,
                        );
                    try {
                      if (widget.copyText != null) {
                        await widget.copyText!(text);
                      } else {
                        await Clipboard.setData(ClipboardData(text: text));
                      }
                      if (_current(epoch)) setState(() => _copied = true);
                    } catch (_) {
                      if (_current(epoch))
                        setState(
                          () => _actionError = const OperationFailure(
                            FailureCode.storageUnavailable,
                          ),
                        );
                    }
                  },
                  child: const Text('Копировать задание'),
                ),
                if (_copied) const Text('Задание скопировано'),
              ],
            ),
          if (_form) _formWidget(),
          if (!nested) ...[
            DeckSearch(
              controller: _search,
              label: _mobile
                  ? 'Поиск на странице'
                  : 'Поиск на странице — название, версия, служба, путь',
              onChanged: (v) => setState(() {
                _query = v.toLowerCase();
                _resetExpansion();
              }),
            ),
            const SizedBox(height: 8),
            if (!_loading &&
                _loadError == null &&
                _cards != null &&
                cards.isEmpty)
              DeckNotice(
                title: 'Карточек ПО нет',
                message: 'Добавьте карточку или подготовьте задание для внешнего ИИ-клиента с доступом MCP.',
                tone: DeckTone.neutral,
                actions: [
                  if (_mobile)
                    DeckButton(
                      onPressed: _pending
                          ? null
                          : () => _setDraftState(() {
                              _analysis = true;
                              _copied = false;
                            }),
                      child: const Text('Подготовить задание для ИИ'),
                    ),
                ],
              ),
            if (!_loading &&
                _loadError == null &&
                cards.isNotEmpty &&
                visible.isEmpty)
              DeckNotice(
                title: 'Ничего не найдено',
                message:
                    'На этой странице ПО нет совпадений по запросу «${_search.text}».',
                tone: DeckTone.neutral,
                actions: [
                  DeckButton(
                    onPressed: () => setState(() {
                      _search.clear();
                      _query = '';
                      _resetExpansion();
                    }),
                    child: const Text('Сбросить поиск'),
                  ),
                ],
              ),
            if (visible.isNotEmpty) _softwareTable(visible),
            if (!_mobile && selected != null) _softwareDetails(selected),
            if (_cardPage > 0 || _cards?.nextCursor != null)
              DeckPagination(
                page: _cardPage,
                hasMore: _cards?.nextCursor != null,
                pending: _loading,
                onPageChanged: (p) => _page(false, p),
              ),
          ] else if (!_form && !_analysis && selected != null)
            _softwareDetails(selected),
        ] else if (_mobile && _note) ...[
          DeckSectionHeader(title: _historyName ?? 'История хоста'),
          _noteWidget(),
        ] else ...[
          if (_historySoftwareId == null && widget.owner.latestCheck != null)
            _LatestCheck(
              key: ValueKey((
                widget.owner,
                widget.actor,
                widget.profile.profileId,
              )),
              owner: widget.owner,
              actor: widget.actor,
              profile: widget.profile.profileId,
            ),
          if (widget.owner.checkHistory != null)
            _CheckHistory(
              key: ValueKey((
                widget.owner,
                widget.actor,
                widget.profile.profileId,
                _historySoftwareId,
                'checks',
              )),
              owner: widget.owner,
              actor: widget.actor,
              profile: widget.profile.profileId,
              card: _historySoftwareId,
            ),
          DeckSectionHeader(
            title: _historySoftwareId == null
                ? 'История хоста'
                : 'История: ${_historyName ?? 'карточка'}',
            description: 'Хранятся последние 10 000 событий приложения. Сообщения отражают сведения автора.',
          ),
          DeckActions(
            children: [
              if (_mobile)
                IconButton(
                  tooltip: 'Обновить список',
                  onPressed: _loading ? null : () => _load(reset: true),
                  icon: const Icon(Icons.refresh),
                ),
              if (_historySoftwareId != null)
                DeckButton(
                  onPressed: _pending || _note ? null : () => _historyFor(null),
                  child: const Text('История хоста'),
                ),
              DeckButton(
                onPressed: _pending || _note || !canNote
                    ? null
                    : () => _setDraftState(() {
                        _note = true;
                        _noteMutationId = null;
                      }),
                child: const Text('Написать сообщение'),
              ),
            ],
          ),
          if (_note) _noteWidget(),
          if (!_loading && _history?.items.isEmpty == true)
            const Text('Событий пока нет'),
          if (_mobile)
            for (final event
                in _history?.items.whereType<SoftwareEventView>() ??
                    <SoftwareEventView>[])
              Padding(
                key: ValueKey(event.eventId),
                padding: const EdgeInsets.only(bottom: 8),
                child: _event(event),
              )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 480),
              child: SingleChildScrollView(
                primary: false,
                key: ValueKey((_historySoftwareId, _historyPage)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final event
                        in _history?.items.whereType<SoftwareEventView>() ??
                            <SoftwareEventView>[])
                      _event(event),
                  ],
                ),
              ),
            ),
          if (_historyPage > 0 || _history?.nextCursor != null)
            DeckPagination(
              page: _historyPage,
              hasMore: _history?.nextCursor != null,
              pending: _loading,
              onPageChanged: (p) => _page(true, p),
            ),
        ],
      ],
    );
    if (!_mobile) return content;
    Object page() {
      if (_form) return ('edit', _editing);
      if (_analysis) return 'analysis';
      if (_note) return ('note', _historySoftwareId);
      if (_showHistory) return ('history', _historySoftwareId, _historyPage);
      if (selected != null) return ('details', selected.softwareId);
      return ('catalog', _cardPage);
    }

    return widget.mobilePage!(
      content,
      (widget.profile.connectionRevision, page()),
      nested ? _back : null,
      _form || _note
          ? MobileEditorActions(
              pending: _pending,
              onCancel: _back,
              onSave: _form ? (_editConflict ? null : _save) : _addNote,
              saveLabel: _form ? 'Сохранить карточку' : 'Добавить сообщение',
              cancelLabel: _form ? 'Отмена' : 'Отменить сообщение',
            )
          : null,
    );
  }
}

class _LatestCheck extends StatefulWidget {
  const _LatestCheck({
    super.key,
    required this.owner,
    required this.actor,
    required this.profile,
    this.card,
    this.revision,
  });
  final SoftwareOwner owner;
  final UiActor actor;
  final String profile;
  final String? card;
  final int? revision;
  @override
  State<_LatestCheck> createState() => _LatestCheckState();
}

class _LatestCheckState extends State<_LatestCheck> {
  late final StreamSubscription<void> _changes;
  Map<String, dynamic>? facts;
  int request = 0;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    _changes = widget.owner.repository.observationChanges.listen(
      (_) => _load(),
    );
    _load();
  }

  Future<void> _load() async {
    final id = ++request;
    if (facts != null) setState(() => facts = null);
    try {
      final value = await widget.owner.latestCheck!(
        widget.actor,
        widget.profile,
        widget.card,
        widget.revision,
      );
      if (mounted && id == request)
        setState(() {
          facts = value;
          failed = false;
        });
    } catch (_) {
      if (mounted && id == request) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    _changes.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (failed)
      return const Text('Не удалось прочитать результат проверки обновлений');
    final f = facts;
    if (f == null) return const SizedBox.shrink();
    return _checkFacts(
      f,
      widget.card == null ? 'Проверка обновлений ОС' : 'Проверка обновлений ПО',
    );
  }
}

Widget _checkFacts(Map<String, dynamic> f, String title) {
  const labels = {
    'checking': 'Проверка',
    'detected': 'Обновление найдено',
    'verified': 'Источник проверен',
    'planned': 'Установка запланирована',
    'installing': 'Установка',
    'installed': 'Установлено',
    'healthy': 'Работоспособность подтверждена',
    'recorded': 'Результат сохранён',
    'unchanged': 'Обновлений нет',
    'blocked': 'Проверка остановлена',
    'unhealthy': 'Обнаружена неисправность',
    'unknown': 'Неизвестно',
    'notApplicable': 'Не применимо',
  };
  String display(String key) {
    final v = f[key];
    if (v == null) return 'Неизвестно';
    if (v is bool) return v ? 'Да' : 'Нет';
    if (key == 'updateState' || key == 'healthStatus')
      return labels[v] ?? v.toString();
    if (key == 'lastCheckedAt' || key == 'lastUpdatedAt')
      return DateTime.parse(v as String).toLocal().toString().split('.').first;
    return v.toString();
  }

  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DeckSectionHeader(title: title, description: 'Сведения внешнего агента'),
      for (final entry in {
        'updateState': 'Этап',
        if (f['blockedReason'] != null) 'blockedReason': 'Причина остановки',
        'lastCheckedAt': 'Проверено',
        'installedVersion': 'Установленная версия',
        'runningVersion': 'Версия процесса',
        'availableVersion': 'Доступная версия',
        'releaseSource': 'Источник',
        'installationMethod': 'Способ установки',
        'healthStatus': 'Работоспособность',
        'restartRequired': 'Требуется перезапуск',
        'lastUpdatedAt': 'Последняя установка',
      }.entries)
        DeckKeyValue(
          label: entry.value,
          value: display(entry.key),
          selectable: true,
        ),
    ],
  );
}

class _CheckHistory extends StatefulWidget {
  const _CheckHistory({
    super.key,
    required this.owner,
    required this.actor,
    required this.profile,
    required this.card,
  });
  final SoftwareOwner owner;
  final UiActor actor;
  final String profile;
  final String? card;
  @override
  State<_CheckHistory> createState() => _CheckHistoryState();
}

class _CheckHistoryState extends State<_CheckHistory> {
  final cursors = <String?>[null];
  late final StreamSubscription<void> changes;
  int request = 0, page = 0;
  String? next, loadError;
  List<Map<String, dynamic>> items = [];
  bool loading = false;
  @override
  void initState() {
    super.initState();
    changes = widget.owner.repository.observationChanges.listen((_) => load(0));
    load(0);
  }

  @override
  void dispose() {
    changes.cancel();
    super.dispose();
  }

  Future<void> load(int index) async {
    final id = ++request;
    if (index == cursors.length) cursors.add(next);
    final cursor = cursors[index];
    setState(() {
      loading = true;
      loadError = null;
      items = [];
    });
    try {
      final result = await widget.owner.checkHistory!(
        widget.actor,
        widget.profile,
        widget.card,
        cursor,
      );
      if (!mounted || id != request) return;
      setState(() {
        page = index;
        cursors.length = index + 1;
        items = (result['items'] as List).cast<Map<String, dynamic>>();
        next = result['nextCursor'] as String?;
        loading = false;
      });
    } catch (error) {
      if (mounted && id == request)
        setState(() {
          loading = false;
          loadError = error is OperationException && error.code == 'HISTORY_GAP'
              ? 'История проверок изменилась. Загрузите её с первой страницы.'
              : 'Не удалось прочитать историю проверок.';
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DeckSectionHeader(
          title: 'История проверок обновлений',
          description:
              'Все агенты · до 30 дней и до 10 000 проверок на все профили',
        ),
        if (loadError case final message?) ...[
          Text(message),
          DeckButton(
            onPressed: () => load(0),
            child: const Text('Повторить загрузку проверок'),
          ),
        ] else if (!loading && page == 0 && items.isEmpty)
          const Text('Нет сохранённых записей о проверках'),
        for (final item in items)
          DeckSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _checkFacts(
                  item['observation'] as Map<String, dynamic>,
                  '${item['cardId'] ?? 'ОС'} · ${item['at']}',
                ),
                DeckKeyValue(
                  label: 'Проверка',
                  value: item['checkId'] as String,
                  selectable: true,
                ),
                if (item['operationId'] != null)
                  DeckKeyValue(
                    label: 'Операция',
                    value: item['operationId'] as String,
                    selectable: true,
                  ),
              ],
            ),
          ),
        if (loadError == null && (page > 0 || next != null))
          DeckPagination(
            page: page,
            hasMore: next != null,
            pending: loading,
            onPageChanged: load,
          ),
      ],
    );
  }
}
