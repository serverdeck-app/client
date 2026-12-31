import 'package:dartssh2/dartssh2.dart';

import '../domain/actor.dart';
import '../domain/models.dart';
import '../operations/command_port.dart';
import '../operations/file_port.dart';
import '../operations/operation_store.dart' show OperationException;
import '../profiles/credential_input.dart';
import '../software/software_models.dart';
import 'models.dart';
import 'path_rules.dart';

/// Retain the selected path, never a position in a potentially refreshed list.
final class ConfigLink {
  const ConfigLink(this.card, this.path);
  final SoftwareCardView card;
  final String path;
  bool matches(ProfileView profile, SoftwareCardView? latest) {
    if (latest == null || !validFilePath(path)) return false;
    bool same(SoftwareCardView c) =>
        c.currentTarget &&
        c.softwareId == card.softwareId &&
        c.revision == card.revision &&
        c.profileId == profile.profileId &&
        c.endpointId == profile.endpointId &&
        c.host == normalizeHost(profile.host) &&
        c.port == profile.port &&
        c.username == profile.username &&
        c.card.configPaths.contains(path);
    return same(card) && same(latest);
  }
}

/// Reads the canonical profile and card synchronously at the last send boundary.
/// The asynchronous get also passes through the ordinary software command gate.
final class FileSources {
  const FileSources({
    required this.actor,
    required this.port,
    required this.admitted,
    required this.matches,
    required this.session,
    required this.getCard,
    required this.card,
    required this.changes,
  });
  final UiActor actor;
  final CommandPort port;
  final bool Function() admitted;
  final bool Function(ProfileView profile) matches;
  final String? Function(String profileId) session;
  final Future<SoftwareCardView?> Function(String id) getCard;
  final SoftwareCardView? Function(String id) card;
  final List<Stream<void>> changes;

  FileSession bind(ProfileView profile) {
    if (!admitted()) throw const FileIssue('REVOKED');
    if (!matches(profile)) throw const FileIssue('STALE');
    final id = session(profile.profileId);
    if (id == null) throw const FileIssue('NOT_CONNECTED');
    final binding = port.bindCommand(actor, profile.profileId);
    if (binding.startFiles == null) throw const FileIssue('UNSUPPORTED');
    return FileSession._(this, profile, id, binding)..check();
  }
}

final class FileSession {
  FileSession._(this.sources, this.profile, this.sessionId, this.binding);
  final FileSources sources;
  final ProfileView profile;
  final String sessionId;
  final CommandBinding binding;
  void check([ConfigLink? config]) {
    if (!sources.admitted()) throw const FileIssue('REVOKED');
    if (!sources.matches(profile)) throw const FileIssue('STALE');
    if (sources.session(profile.profileId) != sessionId)
      throw const FileIssue('NOT_CONNECTED');
    binding.check();
    if (config != null &&
        !config.matches(profile, sources.card(config.card.softwareId)))
      throw const FileIssue('STALE');
  }

  FileLease start(void Function() guard) {
    guard();
    if (!binding.available()) throw const FileIssue('BUSY');
    return binding.startFiles!(guard);
  }
}

String fileIssue(Object error) {
  final String code = switch (error) {
    FileIssue e => e.code,
    // Domain conflicts here signal the SSH admission gate, never a path
    // collision. Remote and document conflicts use FileIssue instead.
    OperationFailure(
      code: FailureCode.conflict || FailureCode.cleanupRequired,
    ) =>
      'REVOKED',
    OperationFailure e => e.code.wire,
    OperationException e => e.code,
    SSHOwnedSftpError e => e.code,
    SSHChannelCapacityError() => 'BUSY',
    SftpStatusError e => switch (e.code) {
      0 || 1 => 'INVALID_RESPONSE',
      SftpStatusCode.permissionDenied => 'PERMISSION_DENIED',
      SftpStatusCode.noSuchFile => 'NOT_FOUND',
      SftpStatusCode.opUnsupported => 'UNSUPPORTED',
      SftpStatusCode.badMessage => 'INVALID_RESPONSE',
      SftpStatusCode.noConnection ||
      SftpStatusCode.connectionLost => 'NETWORK_ERROR',
      _ => 'SFTP_FAILED',
    },
    SftpAbortError() => 'NETWORK_ERROR',
    SftpExtensionError() => 'UNSUPPORTED',
    SftpError e when e.message.startsWith('Version mismatch:') => 'UNSUPPORTED',
    SftpError() ||
    SSHPacketError() ||
    FormatException() ||
    RangeError() => 'INVALID_RESPONSE',
    _ => 'NETWORK_ERROR',
  };
  return switch (code) {
    'ACCESS_REVOKED' ||
    'AUTH_REQUIRED' ||
    'TRUST_REQUIRED' ||
    'HOST_KEY_CHANGED' => 'REVOKED',
    'PROFILE_NOT_FOUND' || 'SOFTWARE_NOT_FOUND' => 'STALE',
    'SSH_LOCAL_CAPACITY' || 'RESOURCE_EXHAUSTED' => 'BUSY',
    'SSH_CHANNEL_OPEN_TIMEOUT' => 'TIMEOUT',
    'UNSUPPORTED_SERVER' ||
    'SFTP_UNAVAILABLE' ||
    'SSH_SUBSYSTEM_REJECTED' => 'UNSUPPORTED',
    'NOT_CONNECTED' ||
    'REVOKED' ||
    'STALE' ||
    'SHUTTING_DOWN' ||
    'INVALID_PATH' ||
    'UNSUPPORTED_TYPE' ||
    'UNSUPPORTED_TEXT' ||
    'LIMIT' ||
    'BUSY' ||
    'TIMEOUT' ||
    'NETWORK_ERROR' ||
    'UNSUPPORTED' ||
    'INVALID_RESPONSE' ||
    'NOT_FOUND' ||
    'PERMISSION_DENIED' ||
    'CONFLICT' ||
    'NOT_EMPTY' ||
    'SFTP_FAILED' ||
    'LOCAL_IO' ||
    'CANCELLED' => code,
    _ => 'NETWORK_ERROR',
  };
}
