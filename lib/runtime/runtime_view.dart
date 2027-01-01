import 'dart:async';

import 'package:flutter/material.dart';

import '../shell/foundation_shell.dart';
import '../ui/deck_components.dart';
import 'runtime_coordinator.dart';
import 'feature_runtime.dart';
import '../profiles/profile_controller.dart';
import '../profiles/profile_view.dart';
import '../profiles/import_view.dart';
import '../profiles/catalog_owner.dart';
import '../mcp/settings_controller.dart';
import '../mcp/codex_connect.dart';
import 'application_settings_view.dart';
import '../updates/update_owner.dart';
import '../updates/update_view.dart';
import '../monitoring/monitoring_owner.dart';
import 'native_platform.dart';
import 'owned_settings_route.dart';
import 'platform_ports.dart';

/// C17 shell with C01/C02/C10/C11/C12 content; feature slots are supplied by 003.
class RuntimeView extends StatefulWidget {
  const RuntimeView({
    super.key,
    required this.runtime,
    this.features,
    this.monitoring,
    this.updates,
    this.capabilities = PlatformCapabilities.windows,
  });
  final RuntimeCoordinator runtime;
  final FeatureRuntime? features;
  final PlatformCapabilities capabilities;

  /// Optional owner injection for isolated activation tests/composition.
  final MonitoringOwner? monitoring;
  final UpdateOwner? updates;
  @override
  State<RuntimeView> createState() => _RuntimeViewState();
}

class _RuntimeViewState extends State<RuntimeView> with WidgetsBindingObserver {
  RuntimeCoordinator get runtime => widget.runtime;
  ProfileController? _profiles;
  McpSettingsController? _settings;
  CodexConnect? _codexConnect;
  DialogRoute<bool>? _consent;
  UpdateRestartPrompt? _restartPrompt;
  OwnedSettingsRoute _applicationSettings = OwnedSettingsRoute();
  MonitoringOwner? get _monitoring =>
      widget.monitoring ?? widget.features?.monitoringOwner;
  bool get _hasSettings =>
      _updates != null ||
      widget.features?.sync != null ||
      widget.features?.terminalSettings != null;
  UpdateOwner? get _updates => widget.updates ?? widget.features?.updateOwner;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    runtime.addListener(_runtimeChanged);
    _syncMonitoring();
    _startUpdates();
  }

  void _startUpdates() {
    if (runtime.acceptsOperations) unawaited(_updates?.start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.capabilities == PlatformCapabilities.android) _syncMonitoring();
  }

  void _syncMonitoring() {
    // A hidden Activity still owns the same runtime and SSH sessions.
    // Only detachment starts AndroidRuntimePlatform's terminal shutdown.
    final detached =
        widget.capabilities == PlatformCapabilities.android &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.detached;
    _monitoring?.setActive(runtime.acceptsOperations && !detached);
    final keyboardActive =
        runtime.acceptsOperations &&
        runtime.window != WindowState.trayHidden &&
        !_applicationSettings.isOpen &&
        _consent == null &&
        _restartPrompt == null;
    widget.features?.consoleOwner?.setKeyboardActive(keyboardActive);
  }

  void _runtimeChanged() {
    if (!runtime.acceptsOperations) _release();
    _syncMonitoring();
    _startUpdates();
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant RuntimeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.runtime != widget.runtime) {
      oldWidget.runtime.removeListener(_runtimeChanged);
      runtime.addListener(_runtimeChanged);
    }
    final oldMonitoring =
        oldWidget.monitoring ?? oldWidget.features?.monitoringOwner;
    if (oldMonitoring != _monitoring) oldMonitoring?.setActive(false);
    if (oldWidget.runtime != widget.runtime ||
        oldWidget.features != widget.features ||
        oldWidget.updates != widget.updates ||
        !runtime.acceptsOperations)
      _release();
    _syncMonitoring();
    _startUpdates();
  }

  void _release() {
    widget.features?.catalogConsent = null;
    widget.features?.catalogNotice = null;
    _codexConnect?.dispose();
    _codexConnect = null;
    _restartPrompt?.retire();
    _restartPrompt = null;
    _applicationSettings.retire();
    _applicationSettings = OwnedSettingsRoute();
    _profiles?.dispose();
    _settings?.dispose();
    _profiles = null;
    _settings = null;
  }

  void _bind() {
    final f = widget.features;
    if (f == null || !runtime.acceptsOperations) return;
    _profiles ??= ProfileController(
      operations: f.operations,
      catalogOperations: f.operations.catalog,
      actor: f.actors.ui,
      newId: FeatureRuntime.newId,
      updateActivity: f.updateActivity,
      changes: f.connections.changes,
      domainChanges: f.repository.domainChanges,
      onAction: () => unawaited(f.monitoringOwner?.reconcile()),
    );
    if (f.grantOwner != null)
      _settings ??= McpSettingsController(
        owner: f.grantOwner!,
        codex: f.codex,
        actor: f.actors.ui,
        retryTransport: f.retryMcp,
        transportError: () => f.mcpError,
      );
    f.catalogConsent = _askCatalog;
    f.catalogNotice = (message) {
      if (mounted && runtime.admitsNewWork)
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(message)));
    };
    f.workspaceReady();
    if (f.codex case final plugin?) {
      _codexConnect ??= CodexConnect(
        plugin.inbox,
        f.grants,
        f.actors.ui,
        _askCodex,
        activity: f.updateActivity,
        onError: () {
          if (mounted)
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(
                content: Text(
                  'Не удалось подключить Codex. Проверьте разрешение и состояние MCP в настройках.',
                ),
              ),
            );
        },
      )..start();
    }
  }

  Future<bool> _askCatalog(
    String id,
    ImportController w,
    CatalogImportSource? source,
    bool Function() live,
  ) async {
    bool current() =>
        mounted && runtime.admitsNewWork && live() && !w.closed && !w.stale;
    if (!current() ||
        _consent != null ||
        _restartPrompt != null ||
        !await runtime.revealForConsent() ||
        !current() ||
        _consent != null)
      return false;
    final navigator = Navigator.of(context, rootNavigator: true);
    final prompt = _consent = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => DeckDialogLayout(
        title: source != null
            ? 'Разрешить выбор источника?'
            : 'Подтвердите добавление серверов',
        target: Text('Клиент MCP · $id'),
        child: source != null
            ? Text(
                'Формат — ${source.label}. Агент увидит проверенные поля серверов из выбранного источника.',
              )
            : ListenableBuilder(
                listenable: w,
                builder: (context, _) {
                  if (w.busy) return const Text('Сохранение…');
                  if (w.plan == null) return const SizedBox.shrink();
                  return ImportView(controller: w);
                },
              ),
        actions: [
          DeckButton(
            onPressed: () => navigator.pop(false),
            child: const Text('Отменить'),
          ),
          if (source != null)
            DeckButton(
              onPressed: () => navigator.pop(true),
              child: const Text('Выбрать источник'),
            ),
        ],
      ),
    );
    _syncMonitoring();
    final timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (prompt.isActive &&
          (!current() || source == null && !w.busy && w.plan == null))
        navigator.removeRoute(prompt);
    });
    try {
      final accepted = await navigator.push(prompt);
      if (source == null) await w.settleConfirmation();
      return current() &&
          (source == null ? w.imported.isNotEmpty : accepted == true);
    } finally {
      timer.cancel();
      _consent = null;
      _syncMonitoring();
    }
  }

  Future<bool> _askCodex(bool enable, bool renew, bool Function() live) async {
    bool current() => mounted && runtime.admitsNewWork && live();
    if (!current() ||
        _consent != null ||
        _restartPrompt != null ||
        !await runtime.revealForConsent() ||
        !mounted ||
        !current())
      return false;
    final navigator = Navigator.of(context, rootNavigator: true);
    final prompt = _consent = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => DeckDialogLayout(
        title: renew
            ? 'Продлить доступ Codex?'
            : 'Разрешить подключение Codex?',
        child: DeckFormSection(
          title: 'ServerDeck для Codex',
          children: [
            const Text(
              'Подтвердите, только если вы запустили Codex. Это локальный запрос, приложение не проверяет издателя процесса. Доступ действует для всех профилей Codex этой учётной записи ОС.',
            ),
            if (enable)
              const DeckNotice(
                tone: DeckTone.warning,
                message: 'Будет включён MCP. Другие клиенты с действующими разрешениями также смогут подключаться.',
              ),
            const Text(
              'Плагин сможет менять профили и учётные данные, подтверждать ключи SSH, читать консоли, файлы, метрики и журналы, выполнять произвольные команды с правами SSH и перезапускать службы. Команды могут продолжаться после закрытия чата.',
            ),
            const Text(
              'Срок нового разрешения — 90 дней. Отозвать доступ можно в настройках MCP.',
            ),
          ],
        ),
        actions: [
          DeckButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Отклонить'),
          ),
          DeckButton(
            kind: DeckButtonKind.primary,
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              enable ? 'Включить MCP и разрешить' : 'Разрешить доступ',
            ),
          ),
        ],
      ),
    );
    _syncMonitoring();
    final deadline = Stopwatch()..start();
    final timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if ((!current() || deadline.elapsed.inSeconds >= 65) && prompt.isActive) {
        navigator.removeRoute(prompt);
      }
    });
    try {
      return await navigator.push(prompt) == true &&
          current() &&
          deadline.elapsed.inSeconds < 65;
    } finally {
      timer.cancel();
      _consent = null;
      if (mounted) _syncMonitoring();
    }
  }

  Future<void> _restart(UpdateOwner owner) async {
    if (_restartPrompt != null ||
        _applicationSettings.isOpen ||
        !runtime.acceptsOperations ||
        owner != _updates ||
        !owner.canRestart)
      return;
    final prompt = _restartPrompt = UpdateRestartPrompt();
    bool current() =>
        mounted &&
        identical(prompt, _restartPrompt) &&
        identical(owner, _updates) &&
        runtime.acceptsOperations;
    _syncMonitoring();
    try {
      final error = await prompt.request(
        context,
        owner,
        runtime.requestUpdateRestart,
        isCurrent: current,
      );
      if (current() && error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            showCloseIcon: true,
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
          ),
        );
      }
    } finally {
      if (mounted && identical(prompt, _restartPrompt)) {
        _restartPrompt = null;
        _syncMonitoring();
      }
    }
  }

  Widget _restartShortcut(UpdateOwner owner) => ListenableBuilder(
    listenable: owner,
    builder: (context, _) {
      if (!owner.canRestart) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Tooltip(
          message:
              'Установить ServerDeck ${owner.snapshot.preparedVersion} и перезапустить приложение',
          child: DeckButton(
            kind: DeckButtonKind.primary,
            onPressed: () => _restart(owner),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ExcludeSemantics(child: Icon(Icons.restart_alt)),
                SizedBox(width: 8),
                Flexible(child: Text('Перезапустить')),
              ],
            ),
          ),
        ),
      );
    },
  );

  Future<void> _openImport() async {
    final f = widget.features;
    final session = _applicationSettings;
    if (f == null ||
        session.isOpen ||
        _restartPrompt != null ||
        !runtime.acceptsOperations)
      return;
    try {
      final wizard = await f.catalog.openImport(f.actors.ui);
      try {
        if (!mounted ||
            !identical(session, _applicationSettings) ||
            !runtime.acceptsOperations ||
            _restartPrompt != null)
          return;
        await session.show(
          context,
          title: 'Импорт серверов',
          updateActivity: f.updateActivity,
          child: ImportView(controller: wizard),
          onChanged: () {
            if (mounted && identical(session, _applicationSettings))
              _syncMonitoring();
          },
        );
      } finally {
        wizard.dispose();
      }
    } catch (_) {
      if (mounted && identical(session, _applicationSettings)) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось открыть импорт. Обновите список серверов и повторите попытку.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _openApplicationSettings() async {
    if (_applicationSettings.isOpen ||
        _restartPrompt != null ||
        !runtime.acceptsOperations ||
        !_hasSettings)
      return;
    final session = _applicationSettings;
    await session.show(
      context,
      updateActivity: widget.capabilities.supportsUpdates
          ? runtime.updateActivity
          : null,
      child: ApplicationSettingsView(
        release: runtime.platform.release,
        updates: _updates,
        sync: widget.features?.sync,
        platform: widget.capabilities == PlatformCapabilities.android
            ? 'android'
            : 'windows',
        mcp: _settings,
        terminalSettings: widget.features?.terminalSettings,
        newTerminalProfileId: widget.features?.terminalSettings == null
            ? null
            : FeatureRuntime.newId,
        onUpdateRestart: runtime.requestUpdateRestart,
        automaticUpdateWait: runtime.automaticUpdateWait,
      ),
      onChanged: () {
        if (mounted && identical(session, _applicationSettings))
          _syncMonitoring();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    _bind();
    final Widget content;
    if (runtime.state == RuntimeState.starting) {
      content = const DeckNotice(
        title: 'Открываем данные',
        message: 'Подождите',
        tone: DeckTone.running,
      );
    } else if (runtime.state == RuntimeState.storageBlocked) {
      content = DeckNotice(
        title: runtime.openingBusy
            ? 'Приложение временно занято'
            : 'Данные недоступны',
        message: runtime.error ?? 'Не удалось открыть данные',
        tone: DeckTone.error,
        actions: [
          DeckButton(
            child: const Text('Повторить'),
            onPressed: runtime.retryOpen,
          ),
        ],
      );
    } else if (runtime.state == RuntimeState.shuttingDown ||
        runtime.state == RuntimeState.shutdownBlocked) {
      content = DeckNotice(
        title: runtime.state == RuntimeState.shutdownBlocked
            ? 'Завершение приостановлено'
            : 'Завершаем работу',
        message: runtime.error ?? 'Сохраняем данные и закрываем подключения',
        tone: runtime.error == null ? DeckTone.running : DeckTone.error,
        actions: [
          if (runtime.state == RuntimeState.shutdownBlocked)
            DeckButton(
              onPressed: runtime.requestExit,
              child: Text(
                runtime.updateRestartRequested
                    ? 'Повторить завершение обновления'
                    : 'Повторить завершение',
              ),
            ),
        ],
      );
    } else {
      content = const DeckNotice(
        title: 'Серверов пока нет',
        message: 'Данные открыты. Добавленных серверов пока нет.',
        tone: DeckTone.neutral,
      );
    }
    final body = widget.capabilities.supportsTray && !runtime.trayAvailable
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const DeckNotice(
                title: 'Значок трея недоступен',
                message: 'Окно останется доступным. Повторите создание значка.',
                tone: DeckTone.error,
              ),
              content,
            ],
          )
        : content;
    final commands = runtime.acceptsOperations
        ? widget.features?.commandOwner
        : null;
    final status = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (commands != null)
          Stack(
            fit: StackFit.passthrough,
            children: [
              // Reserve the same height for one and two digits at any text scale.
              const Opacity(
                opacity: 0,
                child: DeckStatus(label: 'MCP · активно 88'),
              ),
              ListenableBuilder(
                listenable: commands.revision,
                builder: (context, _) {
                  final count = commands.activeCount;
                  return DeckStatus(
                    label: 'MCP · активно $count',
                    tone: count == 0 ? DeckTone.neutral : DeckTone.running,
                  );
                },
              ),
            ],
          ),
        if (widget.capabilities != PlatformCapabilities.android)
          ValueListenableBuilder<String?>(
            valueListenable: runtime.platform.release,
            builder: (context, release, _) => DeckKeyValue(
              label: 'Версия ServerDeck',
              value: release == null || release.isEmpty
                  ? 'Не определена'
                  : release,
            ),
          ),
        if (runtime.acceptsOperations &&
            widget.capabilities.supportsUpdates &&
            _updates != null)
          _restartShortcut(_updates!),
      ],
    );
    final recovery = widget.capabilities.supportsTray && !runtime.trayAvailable
        ? DeckButton(
            child: const Text('Повторить создание значка'),
            onPressed: runtime.retryTray,
          )
        : null;
    if (runtime.acceptsOperations && _profiles != null) {
      return ProfileViewPanel(
        controller: _profiles!,
        files: widget.features!.files,
        onImport: widget.features!.catalog.supportsImport ? _openImport : null,
        pickKey: widget.features!.keyPicker.pickPrivateKey,
        capabilities: widget.capabilities,
        monitoring: _monitoring,
        journals: widget.features?.journalsOwner,
        consoles: widget.features?.consoleOwner,
        commands: commands,
        onRevokeOperationGrant: widget.features?.grantOwner == null
            ? null
            : (client, version) async {
                final features = widget.features!;
                await features.grantOwner!.revoke(
                  features.actors.ui,
                  client,
                  confirmed: true,
                  expectedVersion: version,
                );
                await _settings?.refresh();
              },
        software: widget.features?.software,
        applicationStatus: status,
        onApplicationSettings: !_hasSettings ? null : _openApplicationSettings,
        runtimeNotice:
            widget.capabilities.supportsTray && !runtime.trayAvailable
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const DeckNotice(
                    title: 'Значок трея недоступен',
                    message: 'Окно останется доступным.',
                    tone: DeckTone.error,
                  ),
                  recovery!,
                ],
              )
            : null,
      );
    }
    return FoundationShell(
      state: ReadinessState.ready,
      singlePane: widget.capabilities == PlatformCapabilities.android,
      sidebar: const Text('Серверы'),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            body,
            if (widget.capabilities == PlatformCapabilities.android) status,
            if (runtime.acceptsOperations && _hasSettings)
              DeckButton(
                onPressed: _openApplicationSettings,
                child: const Text('Настройки приложения'),
              ),
          ],
        ),
      ),
      status: status,
      recoveryAction: recovery,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    runtime.removeListener(_runtimeChanged);
    _monitoring?.setActive(false);
    _release();
    super.dispose();
  }
}
