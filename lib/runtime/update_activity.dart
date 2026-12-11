import 'dart:async';

import 'package:flutter/foundation.dart';

enum UpdateBlocker {
  window('Ожидание скрытия окна в трей.'),
  connection(
    'Ожидание завершения подключения, сеанса SSH или проверки доверия.',
  ),
  console('Ожидание закрытия консоли.'),
  mcp('Ожидание завершения запроса MCP.'),
  data('Ожидание завершения операции с данными.'),
  dialog('Ожидание закрытия диалога или сохранения формы.'),
  unknown('Ожидание подтверждения безопасного перезапуска.');

  const UpdateBlocker(this.message);
  final String message;
}

/// Windows work admission and its UI projection share the same isolate.
final class UpdateActivity extends ChangeNotifier {
  final _active = <UpdateBlocker, int>{};
  bool _disposed = false;
  Completer<bool>? _reservation;
  bool _closed = false;
  int revision = 0;

  Future<bool>? get pendingAdmission =>
      _reservation?.future ?? (_closed ? Future.value(false) : null);

  void closeAdmission() => _reservation = Completer<bool>();

  void resolveAdmission(bool resume) {
    final reservation = _reservation;
    _reservation = null;
    if (!resume) _closed = true;
    reservation?.complete(resume);
  }

  UpdateBlocker? get blocker {
    for (final kind in UpdateBlocker.values) {
      if (_active.containsKey(kind)) return kind;
    }
    return null;
  }

  VoidCallback begin(UpdateBlocker kind) {
    _active.update(kind, (count) => count + 1, ifAbsent: () => 1);
    changed();
    var active = true;
    return () {
      if (!active) return;
      active = false;
      final count = _active[kind]!;
      if (count == 1) {
        _active.remove(kind);
      } else {
        _active[kind] = count - 1;
      }
      changed();
    };
  }

  void changed() {
    if (_disposed) return;
    revision++;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    resolveAdmission(false);
    super.dispose();
  }
}
