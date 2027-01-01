import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import '../connections/connection_owner.dart';
import '../files/files_owner.dart';
import '../files/sftp_port.dart';
import '../files/local_file_port.dart';
import '../software/software_models.dart';
import '../connections/owned_dial.dart';
import '../journals/journal_owner.dart';
import '../connections/host_signature.dart';
import '../connections/private_signer.dart';
import '../connections/pq_kex.dart';
import '../domain/actor.dart';
import '../domain/models.dart';
import '../console/console_owner.dart';
import '../console/console_settings.dart';
import '../domain/app_operations.dart';
import '../domain/canonical_state.dart';
import '../domain/mutation_receipts.dart';
import '../domain/owned_app_operations.dart';
import '../domain/receipt_book.dart';
import '../mcp/grant_owner.dart';
import '../mcp/codex_plugin.dart';
import '../mcp/catalog_tools.dart';
import '../mcp/sftp_tools.dart';
import '../mcp/codex_cli.dart';
import '../mcp/pipe_adapter.dart';
import '../mcp/router.dart';
import '../mcp/tool_schemas.dart';
import '../operations/models.dart';
import '../operations/operation_store.dart';
import '../operations/operation_owner.dart';
import '../operations/admin_tools.dart';
import '../profiles/credential_input.dart';
import '../profiles/catalog_owner.dart';
import '../profiles/key_parse_worker.dart';
import '../profiles/profile_owner.dart';
import '../storage/domain_repository.dart';
import '../software/software_owner.dart';
import '../trust/trust_owner.dart';
import '../monitoring/monitoring_owner.dart';
import '../updates/update_owner.dart';
import 'capability.dart';
import 'native_platform.dart';
import 'local_diagnostics.dart';
import 'platform_ports.dart';
import 'owned_work.dart';
import 'update_activity.dart';
import '../sync/sync_runtime.dart';
import '../sync/sync_http.dart';
import '../sync/sync_transport.dart';

final class _Protector implements SecretProtector {
  const _Protector(this.platform);
  final PlatformSecretPort platform;
  @override
  Future<Uint8List> protect(Uint8List bytes, String purpose) =>
      platform.protect(bytes, purpose);
}

/// Complete owner graph, built before RuntimeCoordinator admits any operations.
final class FeatureRuntime implements RuntimeCapability {
  FeatureRuntime({
    required NativePlatform platform,
    required this.repository,
    required this.signer,
    required this.isRunning,
    this.updateActivity,
  }) : _windows = platform,
       secrets = platform,
       keyPicker = platform,
       _ownerEpoch = platform.epoch,
       _dataRoot = platform.context.dataRoot,
       _beginDial = null,
       _createTransport = null,
       _connectionClock = null,
       _connectionSchedule = null,
       capabilities = PlatformCapabilities.windows {
    _buildShared();
    _buildDesktop(
      platform.context,
      NativeMcpPipePort(platform),
      NativeUpdatePort(platform),
    );
  }

  FeatureRuntime.android({
    Future<Duration> Function()? pickerClock,
    required this.secrets,
    required this.keyPicker,
    required String ownerEpoch,
    required String dataRoot,
    required this.repository,
    required this.signer,
    required this.isRunning,
    BeginSshDial? beginDial,
    CreateSshConnection? createTransport,
    Duration Function()? connectionClock,
    ScheduleOwnedDeadline? connectionSchedule,
  }) : _windows = null,
       updateActivity = null,
       _ownerEpoch = ownerEpoch,
       _dataRoot = dataRoot,
       _beginDial = beginDial,
       _createTransport = createTransport,
       _connectionClock = connectionClock,
       _connectionSchedule = connectionSchedule,
       capabilities = PlatformCapabilities.android {
    _buildShared(pickerClock: pickerClock);
  }

  FeatureRuntime.unixDesktop({
    LocalFilePort? filePort,
    required this.secrets,
    required this.keyPicker,
    required String ownerEpoch,
    required String dataRoot,
    required this.repository,
    required this.signer,
    required this.isRunning,
    required String cryptoPath,
    required PlatformContext context,
    required McpPipePort pipePort,
    required UpdatePort updatePort,
    CodexCli? codexCli,
    this.updateActivity,
  }) : _windows = null,
       _ownerEpoch = ownerEpoch,
       _dataRoot = dataRoot,
       _beginDial = null,
       _createTransport = null,
       _connectionClock = null,
       _connectionSchedule = null,
       capabilities = PlatformCapabilities.unixDesktop {
    _buildShared(cryptoPath: cryptoPath, filePort: filePort);
    _buildDesktop(context, pipePort, updatePort, codexCli: codexCli);
  }

  void _buildShared({
    String? cryptoPath,
    LocalFilePort? filePort,
    Future<Duration> Function()? pickerClock,
  }) {
    actors = ActorAuthority(_ownerEpoch);
    parser = CancellableKeyParser();
    verifier = HostSignatureVerifier();
    privateSigner = PrivateSigner();
    pqCrypto = PqCryptoPool(
      libraryPath:
          cryptoPath ??
          (_windows == null
              ? 'libserverdeck_crypto.so'
              : '${_windows.context.runtimeRoot}\\serverdeck_crypto.dll'),
    );
    final diagnostics = LocalDiagnostics(_dataRoot);
    connections = ConnectionOwner(
      mobileTrust: capabilities == PlatformCapabilities.android,
      onMonitoringFailure: (reason, phase) =>
          diagnostics.record('monitoring.$phase', reason, StackTrace.current),
      actors: actors,
      repository: repository,
      getGate: () => gate,
      getState: () => state,
      getTrust: () => trust,
      unprotect: secrets.unprotect,
      verifier: verifier,
      signer: privateSigner,
      pqCrypto: pqCrypto,
      newId: newId,
      utcNow: utcNow,
      beginDial: _beginDial,
      createTransport: _createTransport,
      monotonicNow: _connectionClock,
      schedule: _connectionSchedule,
    );
    connections.updateActivity = updateActivity;
    state = CanonicalOperationState(
      actors: actors,
      repository: repository,
      isRunning: () => !_stopped && isRunning(),
      grants: _GrantPolicy(() => grantOwner),
      connections: connections,
    );
    gate = DomainCommandGate(
      actors: actors,
      state: state,
      updateActivity: updateActivity,
      onFailure: (error, stack) => diagnostics.record('command', error, stack),
    );
    final receipts = ReceiptBook(signer, utcNow);
    software = SoftwareOwner(
      gate: gate,
      repository: repository,
      receipts: receipts,
      newId: newId,
      utcNow: utcNow,
    );
    trust = TrustOwner(
      monotonicNow: _connectionClock,
      schedule: _connectionSchedule,
      repository: repository,
      getGate: () => gate,
      connections: connections,
      receipts: receipts,
      newId: newId,
      utcNow: utcNow,
      updateActivity: updateActivity,
    );
    profiles = ProfileOwner(
      onFailure: (error, stack) => diagnostics.record('profile', error, stack),
      gate: gate,
      repository: repository,
      receipts: receipts,
      credentials: CredentialPreparer(_Protector(secrets), parser),
      connections: connections,
      newId: newId,
      utcNow: utcNow,
      updateActivity: updateActivity,
    );
    final picker = keyPicker;
    catalog = CatalogOwner(
      profiles,
      importPort:
          capabilities != PlatformCapabilities.android &&
              picker is PlatformCatalogImportPort
          ? picker as PlatformCatalogImportPort
          : null,
    );
    operations = OwnedAppOperations(
      profiles,
      connections,
      trust,
      catalog: catalog,
    );
    monitoring = MonitoringOwner(
      mobileTrust: capabilities == PlatformCapabilities.android,
      monotonicNow: _connectionClock,
      schedule: _connectionSchedule,
      historyStore: repository,
      operations: operations,
      actor: actors.ui,
      connections: connections,
      isSyncAutoBlocked: connections.isSyncAutoBlocked,
      utcNow: utcNow,
    );
    final mobile = capabilities == PlatformCapabilities.android;
    files = FilesOwner(
      pickerClock: pickerClock,
      android: mobile,
      sources: FileSources(
        actor: actors.ui,
        port: connections,
        admitted: () => !_stopped && state.isAuthorizedNow(actors.ui),
        session: (id) => connections.connection(id).sessionId,
        matches: (profile) => repository.read((r) {
          final p = r.profile(profile.profileId);
          return p != null &&
              p.profileRevision == profile.revision &&
              p.connectionRevision == profile.connectionRevision &&
              p.endpointId == profile.endpointId &&
              p.originalHost == profile.host &&
              p.username == profile.username &&
              p.port == profile.port;
        }),
        getCard: (id) async =>
            (await software.get(actors.ui, id)).value?.software
                as SoftwareCardView?,
        card: (id) => repository.read((r) {
          final c = r.softwareCard(id);
          if (c == null) return null;
          return SoftwareCardView(
            c,
            currentTarget: r.profile(c.profileId)?.endpointId == c.endpointId,
          );
        }),
        changes: [repository.domainChanges, connections.changes],
      ),
      local: filePort ?? PlatformLocalFiles(_ownerEpoch, android: mobile),
      updateActivity: updateActivity,
      newId: newId,
      now: _connectionClock,
      schedule: _connectionSchedule,
    );
    _capabilities = [
      monitoring,
      files,
      software,
      catalog,
      profiles,
      trust,
      connections,
      parser,
      verifier,
      privateSigner,
      pqCrypto,
    ];
  }

  late final String _desktopRelease;
  void _buildDesktop(
    PlatformContext context,
    McpPipePort pipePort,
    UpdatePort updatePort, {
    CodexCli? codexCli,
  }) {
    _desktopRelease = context.release;
    operationStore = OperationStore(
      repository: repository,
      utcNow: utcNow,
      newId: newId,
      protect: secrets.protect,
      unprotect: secrets.unprotect,
    );
    pipe = McpPipeAdapter(
      port: pipePort,
      ownerEpoch: _ownerEpoch,
      getGrants: () => grants,
      getRouter: () => router,
      utcNow: utcNow,
      updateActivity: updateActivity,
      onUnavailable: () =>
          mcpError = 'Канал MCP недоступен. Повторите его запуск в настройках.',
    );
    grants = GrantOwner(
      repository: repository,
      actors: actors,
      getGate: () => gate,
      connections: connections,
      transport: pipe,
      protect: secrets.protect,
      unprotect: secrets.unprotect,
      newId: newId,
      utcNow: utcNow,
      userSid: context.userSid,
      logonSid: context.logonSid,
      exePath: context.exePath,
      onClientInvalidated: (clientId) {
        commands.invalidateClient(clientId);
        consoles.invalidateClient(clientId);
      },
    );
    commands = OperationOwner(
      sshState: (id) => connections.connection(id).state.name,
      sshChanges: connections.changes,
      software: software,
      store: operationStore,
      port: connections,
      state: state,
      actors: actors,
      activity: updateActivity,
      now: _connectionClock,
      schedule: _connectionSchedule ?? ((d, f) => Timer(d, f).cancel),
      recordFault: grants.recordFault,
    );
    files.writes = commands;
    _buildInteractive();
    updates = UpdateOwner(port: updatePort, currentVersion: context.release);
    codex = CodexPlugin(_dataRoot, activity: updateActivity, cli: codexCli);
    _capabilities.insertAll(1, [
      codex!,
      commands,
      consoles,
      consoleSettings,
      updates,
      journals,
      pipe,
      grants,
    ]);
  }

  void _buildInteractive() {
    consoleSettings = ConsoleSettingsOwner(
      actors: actors,
      gate: gate,
      repository: repository,
      onChanged: () => consoles.configurationChanged(),
    );
    consoles = ConsoleOwner(
      onFault: (actor, code) {
        grantOwner?.recordFault(actor, McpFault.classify('console.open', code));
      },
      actors: actors,
      gate: gate,
      state: state,
      repository: repository,
      connections: connections,
      configuration: () => consoleSettings.snapshot,
      newId: newId,
      updateActivity: updateActivity,
    );
    journals = JournalsOwner(
      repository: repository,
      actor: actors.ui,
      connections: connections,
      newId: newId,
      utcNow: utcNow,
      updateActivity: updateActivity,
    );
  }

  final NativePlatform? _windows;
  NativePlatform get platform =>
      _windows ?? (throw UnsupportedError('Desktop platform unavailable'));
  final PlatformSecretPort secrets;
  final PlatformKeyPickerPort keyPicker;
  final PlatformCapabilities capabilities;
  final String _ownerEpoch, _dataRoot;
  final BeginSshDial? _beginDial;
  final CreateSshConnection? _createTransport;
  final Duration Function()? _connectionClock;
  final ScheduleOwnedDeadline? _connectionSchedule;
  OperationOwner? get commandOwner =>
      capabilities.supportsMcp ? commands : null;
  GrantOwner? get grantOwner => capabilities.supportsMcp ? grants : null;
  CatalogConsent? catalogConsent;
  void Function(String)? catalogNotice;
  CodexPlugin? codex;
  void workspaceReady() {
    if (!_stopped) unawaited(codex?.onReady());
  }

  MonitoringOwner? get monitoringOwner =>
      capabilities.supportsMonitoring ? monitoring : null;
  JournalsOwner? get journalsOwner =>
      capabilities.supportsJournals ? journals : null;
  ConsoleOwner? get consoleOwner =>
      capabilities.supportsConsole ? consoles : null;
  ConsoleSettingsOwner? get terminalSettings =>
      capabilities.supportsConsole ? consoleSettings : null;
  UpdateOwner? get updateOwner => capabilities.supportsUpdates ? updates : null;
  final DomainRepository repository;
  SyncRuntime? sync;
  void configureSync({
    required PlatformBrowserPort browser,
    required Future<int> Function() availableStorageBytes,
    required int Function() monotonicMicros,
    PlatformLifecyclePort? lifecycle,
    Future<void> Function()? refreshClock,
    SyncHttpPort? http,
  }) {
    if (_stopped || _registrationClosed || sync != null)
      throw StateError('Sync registration is closed');
    final value = sync = SyncRuntime(
      domain: repository,
      gate: gate,
      actor: actors.owner,
      connections: connections,
      secrets: secrets,
      inspector: parser,
      browser: browser,
      availableStorageBytes: availableStorageBytes,
      newId: newId,
      utcNow: utcNow,
      monotonicMicros: monotonicMicros,
      lifecycle: lifecycle,
      refreshClock: refreshClock,
      isRunning: () => !_stopped && isRunning(),
      transport: (origin) =>
          SyncTransport(origin: origin, http: http ?? DartSyncHttpPort()),
    );
    _capabilities.insert(0, value);
  }

  final ReceiptSigner signer;
  final bool Function() isRunning;
  final UpdateActivity? updateActivity;
  UpdateBlocker? automaticUpdateBlocker() {
    if (!_initialized || _stopped) return UpdateBlocker.unknown;
    return sync?.loginInProgress == true ? UpdateBlocker.data : null;
  }

  late final ActorAuthority actors;
  late final CanonicalOperationState state;
  late final DomainCommandGate gate;
  late final SoftwareOwner software;
  late final FilesOwner files;
  late final CancellableKeyParser parser;
  late final HostSignatureVerifier verifier;
  late final PrivateSigner privateSigner;
  late final PqCryptoPool pqCrypto;
  late final ConnectionOwner connections;
  late final ProfileOwner profiles;
  late final CatalogOwner catalog;
  late final TrustOwner trust;
  late final OperationStore operationStore;
  late final OperationOwner commands;
  late final GrantOwner grants;
  late final McpPipeAdapter pipe;
  late final OwnedAppOperations operations;
  late final ConsoleOwner consoles;
  late final ConsoleSettingsOwner consoleSettings;
  late final MonitoringOwner monitoring;
  late final JournalsOwner journals;
  late final UpdateOwner updates;
  late McpRouter router;
  late final List<RuntimeCapability> _capabilities;
  bool _stopped = false, _initialized = false, _registrationClosed = false;
  String? mcpError;
  @override
  String get id => 'feature-003';
  static int utcNow() => DateTime.now().toUtc().millisecondsSinceEpoch;
  static String newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final text = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    return '${text.substring(0, 8)}-${text.substring(8, 12)}-${text.substring(12, 16)}-${text.substring(16, 20)}-${text.substring(20)}';
  }

  Future<void> initialize() async {
    if (_initialized || _stopped) return;
    _registrationClosed = true;
    if (capabilities.supportsMcp) {
      // A damaged journal must not disable profile access or ordinary MCP reads.
      try {
        await operationStore.initialize();
      } on OperationException {
        // system.status reports storageReady=false. No command may be admitted.
      }
      if (_stopped) return;
    }
    await sync?.initialize();
    if (_stopped) return;
    await journalsOwner?.start();
    if (_stopped) return;
    if (!capabilities.supportsMcp) {
      _initialized = true;
      sync?.activate();
      return;
    }
    try {
      router = McpRouter(
        sftpTools: (actor) {
          final session = SftpSession(
            files,
            actor,
            (id) async {
              final result = await profiles.getProfile(actor, id);
              if (!result.ok) throw result.error!;
              return result.value!.profile;
            },
            (id) async =>
                (await software.get(actor, id)).value?.software
                    as SoftwareCardView?,
            () => !_stopped && state.isAuthorizedNow(actor),
          );
          return SftpTools(session.call, session.close, fileIssue);
        },
        catalogTools: (actor) => CatalogTools(
          catalog,
          repository,
          actor,
          () => !_stopped && state.isAuthorizedNow(actor),
          newId,
          (id, w, source, live) =>
              catalogConsent?.call(id, w, source, live) ?? Future.value(false),
          () => sync?.cycle.view,
          notice: (message) => catalogNotice?.call(message),
        ),
        admin: AdminTools(commands, journals, monitoring),
        storageReady: () => operationStore.ready,
        commands: commands,
        software: software,
        operations: operations,
        consoles: consoles,
        grants: grants,
        schemas: await ToolSchemas.load(),
        release: _desktopRelease,
      );
      if (_stopped) return;
      await pipe.initialize();
      if (_stopped) return;
      await grants.initialize();
      if (_stopped) return;
      await pipe.setEnabled(grants.enabled);
      mcpError = null;
    } catch (_) {
      mcpError = 'MCP недоступен. Профили и SSH продолжают работать.';
      grants.transportReady(false);
      try {
        await pipe.setEnabled(false);
      } catch (_) {}
    }
    _initialized = true;
    sync?.activate();
  }

  Future<void> retryMcp() async {
    if (_stopped) return;
    if (!capabilities.supportsMcp) throw UnsupportedError('MCP unavailable');
    final reservation = updateActivity?.pendingAdmission;
    if (reservation != null && !await reservation) return;
    final release = updateActivity?.begin(UpdateBlocker.mcp);
    try {
      try {
        await pipe.setEnabled(false);
      } catch (_) {
        mcpError = 'Не удалось закрыть прежние каналы MCP. Повторите закрытие.';
        return;
      }
      _initialized = false;
      await initialize();
    } finally {
      release?.call();
    }
  }

  Future<void> _each(Future<void> Function(RuntimeCapability) action) async {
    Object? failure;
    StackTrace? trace;
    await Future.wait(
      _capabilities.map((capability) async {
        try {
          await action(capability);
        } catch (error, stack) {
          failure ??= error;
          trace ??= stack;
        }
      }),
    );
    if (failure != null) Error.throwWithStackTrace(failure!, trace!);
  }

  @override
  Future<void> stopAdmission() async {
    _stopped = true;
    gate.stopAdmission();
    await _each((c) => c.stopAdmission());
  }

  @override
  Future<void> cancelPending() => _each((c) => c.cancelPending());
  @override
  Future<void> closeSessions() => _each((c) => c.closeSessions());
  @override
  Future<void> drain() async {
    await _each((c) => c.drain());
    await gate.drain();
  }

  @override
  Future<void> dispose() async {
    await stopAdmission();
    await cancelPending();
    await closeSessions();
    await drain();
    await _each((c) => c.dispose());
    if (capabilities.supportsMcp) operationStore.dispose();
    signer.dispose();
    repository.disposeNotifications();
  }
}

/// Root-owned delegate: Android has no grant owner and denies every MCP context.
final class _GrantPolicy implements CanonicalGrantAuthorization {
  const _GrantPolicy(this.owner);
  final CanonicalGrantAuthorization? Function() owner;
  @override
  Future<void> authorize(McpActor actor, AuthorizationPoint point) async {
    final current = owner();
    if (current == null) throw const OperationFailure(FailureCode.authRequired);
    await current.authorize(actor, point);
  }

  @override
  bool isAuthorizedNow(McpActor actor) =>
      owner()?.isAuthorizedNow(actor) ?? false;
}
