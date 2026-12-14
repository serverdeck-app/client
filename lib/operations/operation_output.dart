import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../domain/mutation_receipts.dart';
import 'models.dart';
import 'operation_store.dart';

/// No data or credentials in a cursor, only a signed position. The persistent
/// signing key distinguishes a valid old epoch from a forged cursor.
final class OperationCursors {
  OperationCursors(this.store, this.epoch);
  final OperationStore store;
  final String epoch;
  static const _invalid = OperationException('INVALID_CURSOR');
  String _signature(
    GrantKey grant,
    Map<String, Object?> selection,
    String body,
  ) => store.digest('cursor', {
    'client': grant.$1,
    'version': grant.$2,
    'selection': selection,
    'body': body,
  });
  String encode(
    GrantKey grant,
    Map<String, Object?> selection,
    List<Object?> position,
  ) {
    final body = base64Url.encode(
      utf8.encode(jsonEncode([epoch, store.utcNow() + 600000, position])),
    );
    final token = '$body.${_signature(grant, selection, body)}';
    if (token.length > 1024)
      throw const OperationException('RESOURCE_EXHAUSTED');
    return token;
  }

  List<dynamic> decode(
    String cursor,
    GrantKey grant,
    Map<String, Object?> selection,
  ) {
    try {
      if (cursor.length > 1024 ||
          !RegExp(r'^[A-Za-z0-9_-]+={0,2}\.[A-Za-z0-9_-]{43}=$')
              .hasMatch(cursor))
        throw _invalid;
      final parts = cursor.split('.');
      final mac = base64Url.decode(parts.last);
      if (base64Url.encode(mac) != parts.last ||
          !sameReceiptHmac(
            mac,
            base64Url.decode(_signature(grant, selection, parts.first)),
          ))
        throw _invalid;
      final data =
          jsonDecode(utf8.decode(base64Url.decode(parts.first))) as List;
      if (data[0] != epoch || store.utcNow() >= (data[1] as int))
        throw const OperationException('HISTORY_GAP');
      return data[2] as List;
    } on OperationException {
      rethrow;
    } catch (_) {
      throw _invalid;
    }
  }
}

final class OutputPage {
  const OutputPage(this.stdout, this.stderr, this.nextCursor, this.truncated);
  final String stdout, stderr;
  final String? nextCursor;
  final bool truncated;
  Map<String, Object?> toJson() => {
    'stdout': stdout,
    'stderr': stderr,
    'nextCursor': nextCursor,
    'truncated': truncated,
  };
}

final class OperationOutputPool {
  OperationOutputPool({required this.cursors, required this.now});
  final OperationCursors cursors;
  final Duration Function() now;
  static const _slots = 32 * 1024 * 1024 ~/ (_StreamBuffer.capacity * 2);
  final _buffers = <String, OperationOutput>{};
  final _expiry = LinkedHashMap<String, Duration>();
  Timer? _timer;
  bool _closed = false;

  void _prune() {
    while (_expiry.isNotEmpty && _expiry.values.first <= now()) {
      remove(_expiry.keys.first);
    }
  }

  void _arm() {
    _timer?.cancel();
    if (_expiry.isEmpty) return;
    _timer = Timer(_expiry.values.first - now(), () {
      _prune();
      _arm();
    });
  }

  bool available(String id) {
    _prune();
    return _buffers.containsKey(id);
  }

  OperationOutput reserve(String id) {
    if (_closed) throw const OperationException('SHUTTING_DOWN');
    _prune();
    if (_buffers.containsKey(id)) throw const OperationException('CONFLICT');
    if (_buffers.length >= _slots) {
      if (_expiry.isEmpty) throw const OperationException('RESOURCE_EXHAUSTED');
      remove(_expiry.keys.first);
    }
    return _buffers[id] = OperationOutput._();
  }

  void finish(String id, {bool transportLoss = false}) {
    final buffer = _buffers[id];
    if (buffer == null || buffer.finished) return;
    buffer._finish(transportLoss);
    _expiry[id] = now() + const Duration(minutes: 10);
    _arm();
  }

  void remove(String id) {
    _expiry.remove(id);
    _buffers.remove(id)?._clear();
  }

  void dispose() {
    _closed = true;
    _timer?.cancel();
    for (final buffer in _buffers.values) {
      buffer._clear();
    }
    _buffers.clear();
    _expiry.clear();
  }

  /// Local details show the entire retained prefix of each stream. One
  /// malformed input byte can occupy three bytes after UTF-8 replacement.
  OutputPage? localPreview(String id) {
    _prune();
    final buffer = _buffers[id];
    if (buffer == null) return null;
    String render(_StreamBuffer stream) => stream
        .read(
          0,
          _Budget(3 * _StreamBuffer.capacity, _StreamBuffer.capacity),
          true,
        )
        .text;
    return OutputPage(
      render(buffer._stdout),
      render(buffer._stderr),
      null,
      buffer.truncated,
    );
  }

  OutputPage page(
    String id,
    GrantKey grant, {
    String? cursor,
    int maxBytes = 16384,
    int maxLines = 200,
    bool plain = true,
  }) {
    if (maxBytes < 4 || maxBytes > 65536 || maxLines < 1 || maxLines > 1000)
      throw const OperationException('INVALID_ARGUMENT');
    final selection = {
      'tool': 'commands.output',
      'operationId': id,
      'plain': plain,
    };
    final offsets = cursor == null
        ? [0, 0]
        : cursors.decode(cursor, grant, selection);
    _prune();
    final buffer = _buffers[id];
    if (buffer == null) throw const OperationException('OUTPUT_EXPIRED');
    final budget = _Budget(maxBytes, maxLines);
    final out = buffer._stdout.read(offsets[0] as int, budget, plain);
    final err = buffer._stderr.read(offsets[1] as int, budget, plain);
    final done =
        buffer.finished &&
        out.end == buffer._stdout.length &&
        err.end == buffer._stderr.length;
    return OutputPage(
      out.text,
      err.text,
      done ? null : cursors.encode(grant, selection, [out.end, err.end]),
      buffer.truncated,
    );
  }
}

final class OperationOutput {
  OperationOutput._();
  final _stdout = _StreamBuffer(), _stderr = _StreamBuffer();
  int get allocatedBytes =>
      _stdout._data.lengthInBytes + _stderr._data.lengthInBytes;
  bool _transportLoss = false;
  bool get truncated => _transportLoss || _stdout.lost || _stderr.lost;
  bool get finished => _stdout.finished;
  void add(List<int> data, {required bool stderr}) {
    if (!finished) (stderr ? _stderr : _stdout).add(data);
  }

  void _finish(bool transportLoss) {
    _transportLoss = transportLoss;
    _stdout.finish();
    _stderr.finish();
  }

  void _clear() {
    _stdout.clear();
    _stderr.clear();
  }
}

final class _Budget {
  _Budget(this.bytes, this.lines);
  int bytes, lines;
}

enum _Escape { normal, escape, csi, osc, oscEscape }

String plainOutput(String text) {
  if (!RegExp(r'[\x00-\x08\x0b-\x1f\x7f-\x9f]').hasMatch(text)) return text;
  final bytes = utf8.encode(text);
  final buffer = _StreamBuffer(bytes)
    ..length = bytes.length
    ..finished = true;
  return buffer.read(0, _Budget(bytes.length, bytes.length + 1), true).text;
}

final class _StreamBuffer {
  static const capacity = 256 * 1024;
  _StreamBuffer([Uint8List? bytes]) : _data = bytes ?? Uint8List(capacity);
  Uint8List _data;
  int length = 0, _checked = 0;
  bool lost = false, finished = false;
  void add(List<int> input) {
    final count = input.length.clamp(0, capacity - length);
    _data.setRange(length, length + count, input);
    length += count;
    if (count < input.length) lost = true;
    _validate();
  }

  void finish() {
    finished = true;
    _validate();
  }

  void clear() {
    finished = true;
    _data.fillRange(0, length, 0);
    // A closing SSH channel may still retain the job after pool eviction.
    _data = Uint8List(0);
    length = 0;
  }

  void _validate() {
    while (_checked < length) {
      final scalar = _scalar(_checked);
      if (scalar == null) break;
      if (scalar.code < 0) lost = true;
      _checked = scalar.next;
    }
  }

  // Decode a maximal UTF-8 subpart. Incomplete tails are invisible until the
  // next chunk or EOF. A genuine U+FFFD is distinct from a decoding error.
  ({int code, int next})? _scalar(int i) {
    final first = _data[i++];
    if (first < 128) return (code: first, next: i);
    if (first < 0xc2 || first > 0xf4) return (code: -1, next: i);
    final count = first < 0xe0
        ? 1
        : first < 0xf0
        ? 2
        : 3;
    int code = first & (0x3f >> count);
    for (int n = 0; n < count; n++) {
      if (i == length) return finished ? (code: -1, next: i) : null;
      final b = _data[i];
      if (b < 0x80 ||
          b > 0xbf ||
          n == 0 &&
              (first == 0xe0 && b < 0xa0 ||
                  first == 0xed && b > 0x9f ||
                  first == 0xf0 && b < 0x90 ||
                  first == 0xf4 && b > 0x8f)) {
        return (code: -1, next: i);
      }
      i++;
      code = (code << 6) | (b & 63);
    }
    return (code: code, next: i);
  }

  ({String text, int end}) read(int offset, _Budget budget, bool plain) {
    if (offset < 0 || offset > length)
      throw const OperationException('INVALID_CURSOR');
    final text = StringBuffer();
    var i = offset, sequenceStart = offset;
    var state = _Escape.normal;
    var openLine = false;
    while (i < length) {
      final start = i;
      final scalar = _scalar(i);
      if (scalar == null) break;
      final code = scalar.code < 0 ? 0xfffd : scalar.code;
      i = scalar.next;
      if (plain) {
        switch (state) {
          case _Escape.normal:
            if (code == 27 || code == 0x9b || code == 0x9d) {
              sequenceStart = start;
              state = code == 27
                  ? _Escape.escape
                  : code == 0x9b
                  ? _Escape.csi
                  : _Escape.osc;
              continue;
            }
            if ((code < 32 && code != 9 && code != 10) ||
                (code >= 127 && code <= 159))
              continue;
          case _Escape.escape:
            state = switch (code) {
              91 => _Escape.csi,
              93 => _Escape.osc,
              27 => _Escape.escape,
              _ => _Escape.normal,
            };
            continue;
          case _Escape.csi:
            if (code >= 0x40 && code <= 0x7e) state = _Escape.normal;
            continue;
          case _Escape.osc:
          case _Escape.oscEscape:
            if (code == 7 ||
                code == 0x9c ||
                state == _Escape.oscEscape && code == 92) {
              state = _Escape.normal;
            } else {
              state = code == 27 ? _Escape.oscEscape : _Escape.osc;
            }
            continue;
        }
      }
      final bytes = scalar.code < 0 ? 3 : i - start;
      if (budget.lines == 0 || budget.bytes < bytes) {
        budget.bytes = 0;
        i = start;
        break;
      }
      budget.bytes -= bytes;
      text.writeCharCode(code);
      openLine = code != 10;
      if (!openLine) budget.lines--;
    }
    if (openLine) budget.lines--;
    if (!finished && state != _Escape.normal) i = sequenceStart;
    return (text: text.toString(), end: i);
  }
}
