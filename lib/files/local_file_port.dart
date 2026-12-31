import 'dart:async';

import 'package:flutter/services.dart';

import '../domain/models.dart' show isCanonicalUuid;
import 'models.dart';
import 'path_rules.dart' show validFileName;

final class LocalSelection {
  const LocalSelection(this.token, this.name, this.size);
  final String token, name;
  final int? size;
}

abstract interface class LocalFilePort {
  Future<LocalSelection?> pick(String id, {required bool upload});
  Future<int?> verifySource(String id, String token);
  Future<Uint8List?> read(String id, String token, int offset, int count);
  Future<void> write(String id, String token, int offset, Uint8List bytes);
  Future<void> finish(String id, String token);
  Future<void> cancel(String id);
}

final class _Ticket {
  _Ticket(this.id, this.upload);
  final String id;
  final bool upload;
  String? token;
  int? size;
  int offset = 0;
  bool verified = false, eof = false;
  void Function()? interrupt;
}

/// One ticket per engine. FilesOwner controls the deadlines and revokes the
/// ticket immediately on timeout, including during a platform call.
final class PlatformLocalFiles implements LocalFilePort {
  PlatformLocalFiles(
    this._epoch, {
    bool android = false,
    MethodChannel channel = const MethodChannel('serverdeck/files.v1'),
  }) : _android = android,
       _channel = channel;

  final String _epoch;
  final bool _android;
  final MethodChannel _channel;
  _Ticket? _active;

  static const _invalid = FileIssue('INVALID_RESPONSE');
  static const _stale = FileIssue('STALE');
  static final _token = RegExp(r'^[0-9a-f]{32}$');
  static const _codes = {
    'REVOKED',
    'STALE',
    'SHUTTING_DOWN',
    'INVALID_PATH',
    'UNSUPPORTED_TYPE',
    'LIMIT',
    'BUSY',
    'TIMEOUT',
    'UNSUPPORTED',
    'INVALID_RESPONSE',
    'NOT_FOUND',
    'PERMISSION_DENIED',
    'CONFLICT',
    'LOCAL_IO',
  };

  Future<Object?> _invoke(
    String id,
    String method,
    Map<String, Object> args,
  ) async {
    try {
      return await _channel.invokeMethod<Object?>(method, {
        'version': 1,
        'ownerEpoch': _epoch,
        'actionId': id,
        ...args,
      });
    } on PlatformException catch (error) {
      throw FileIssue(_codes.contains(error.code) ? error.code : 'LOCAL_IO');
    } on MissingPluginException {
      throw const FileIssue('UNSUPPORTED');
    } on FormatException {
      throw _invalid;
    } catch (_) {
      throw const FileIssue('LOCAL_IO');
    }
  }

  _Ticket _ticket(String id, String token, {bool? upload}) {
    final ticket = _active;
    if (ticket == null || ticket.id != id || ticket.token != token)
      throw _stale;
    if (ticket.interrupt != null) throw const FileIssue('BUSY');
    if (upload != null && ticket.upload != upload) throw _invalid;
    return ticket;
  }

  Future<T> _call<T>(
    _Ticket ticket,
    String method,
    Map<String, Object> args,
    T Function(Object?) decode,
  ) {
    final result = Completer<T>();
    ticket.interrupt = () => result.completeError(_stale);
    // Completing a cancelled call never depends on the system picker or I/O.
    // A reply belongs to this ticket object even if the engine is reused.
    unawaited(
      _invoke(ticket.id, method, args)
          .then<void>((value) {
            final T decoded;
            try {
              if (_active != ticket) return;
              decoded = decode(value);
            } finally {
              if (value is Uint8List) value.fillRange(0, value.length, 0);
            }
            ticket.interrupt = null;
            result.complete(decoded);
          })
          .catchError((Object error) {
            if (_active != ticket) return;
            ticket.interrupt = null;
            unawaited(cancel(ticket.id).catchError((Object _) {}));
            result.completeError(error is FileIssue ? error : _invalid);
          }),
    );
    return result.future;
  }

  static int? _size(Object? value) {
    if (value == null) return null;
    if (value is! int || value < 0) throw _invalid;
    if (value > fileTransferLimit) throw const FileIssue('LIMIT');
    return value;
  }

  @override
  Future<LocalSelection?> pick(String id, {required bool upload}) async {
    if (!isCanonicalUuid(_epoch) || !isCanonicalUuid(id)) throw _stale;
    if (_active != null) throw const FileIssue('BUSY');
    final ticket = _active = _Ticket(id, upload);
    return _call(
      ticket,
      'pick',
      {'direction': upload ? 'upload' : 'download'},
      (value) {
        if (value == null) {
          _active = null;
          return null;
        }
        if (value is! Map || value.length != 3 || !value.containsKey('size')) {
          throw _invalid;
        }
        final token = value['token'], name = value['name'];
        if (token is! String ||
            token.length != 32 ||
            !_token.hasMatch(token) ||
            name is! String ||
            !validFileName(name)) {
          throw _invalid;
        }
        final size = _size(value['size']);
        if (upload
            ? !_android && size == null
            : size != (_android ? 0 : null)) {
          throw _invalid;
        }
        ticket.token = token;
        if (upload) ticket.size = size;
        return LocalSelection(token, name, size);
      },
    );
  }

  @override
  Future<int?> verifySource(String id, String token) async {
    final ticket = _ticket(id, token, upload: true);
    if (ticket.verified) throw _invalid;
    return _call(ticket, 'verifySource', {'token': token}, (value) {
      if (value is! Map || value.length != 1 || !value.containsKey('size')) {
        throw _invalid;
      }
      final size = _size(value['size']);
      if (ticket.size != null && ticket.size != size) {
        throw const FileIssue('CONFLICT');
      }
      ticket.verified = true;
      return ticket.size = size;
    });
  }

  @override
  Future<Uint8List?> read(
    String id,
    String token,
    int offset,
    int count,
  ) async {
    final ticket = _ticket(id, token, upload: true);
    if (!ticket.verified ||
        ticket.eof ||
        offset != ticket.offset ||
        count < 1 ||
        count > fileChunkLimit ||
        (offset == fileTransferLimit
            ? count != 1
            : offset + count > fileTransferLimit)) {
      throw _invalid;
    }
    return _call(
      ticket,
      'read',
      {'token': token, 'offset': offset, 'count': count},
      (value) {
        final expected = ticket.size;
        if (value == null) {
          if (expected != null && offset != expected)
            throw const FileIssue('CONFLICT');
          ticket.eof = true;
          return null;
        }
        if (value is! Uint8List || value.isEmpty || value.length > count) {
          throw _invalid;
        }
        if (offset + value.length > fileTransferLimit) {
          throw const FileIssue('LIMIT');
        }
        if (expected != null && offset + value.length > expected) {
          throw const FileIssue('CONFLICT');
        }
        ticket.offset += value.length;
        return Uint8List.fromList(value);
      },
    );
  }

  @override
  Future<void> write(
    String id,
    String token,
    int offset,
    Uint8List bytes,
  ) async {
    final ticket = _ticket(id, token, upload: false);
    final count = bytes.length;
    if (offset != ticket.offset || count < 1 || count > fileChunkLimit)
      throw _invalid;
    if (offset + count > fileTransferLimit) throw const FileIssue('LIMIT');
    return _call(
      ticket,
      'write',
      {'token': token, 'offset': offset, 'bytes': bytes},
      (value) {
        if (value is! int || value != count) throw _invalid;
        ticket.offset += count;
      },
    );
  }

  @override
  Future<void> finish(String id, String token) async {
    final ticket = _ticket(id, token);
    if (ticket.upload && !ticket.eof) throw _invalid;
    return _call(ticket, 'finish', {'token': token}, (value) {
      if (value != true) throw _invalid;
      _active = null;
    });
  }

  @override
  Future<void> cancel(String id) async {
    final ticket = _active;
    if (ticket == null || ticket.id != id) return;
    _active = null;
    ticket.interrupt?.call();
    ticket.interrupt = null;
    if (await _invoke(id, 'cancel', const {}) != true) throw _invalid;
  }
}
