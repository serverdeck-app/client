import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum CodexFailure {
  missing(
    'Установите Codex CLI и проверьте PATH, затем перезапустите ServerDeck.',
  ),
  timeout(
    'Codex CLI не ответил за 30 секунд. Проверьте его состояние и повторите.',
  ),
  cli('Проверьте версию Codex CLI и поддержку команд plugin, затем повторите.'),
  storage('Проверьте место на диске и файлы каталога плагина ServerDeck.'),
  newer('Установлена более новая версия плагина. Обновите ServerDeck.'),
  invalidVersion(
    'Не удалось определить версию плагина. Проверьте установку в Codex.',
  ),
  conflict(
    'Проверьте источник serverdeck-local и версию плагина в Codex. Чужой каталог и более новую версию ServerDeck не заменяет.',
  ),
  disabled('Плагин отключён. Включите ServerDeck в Codex и повторите.'),
  busy('Обновление приложения уже началось. Повторите после завершения.');

  const CodexFailure(this.message);
  final String message;
}

abstract interface class CodexCli {
  Future<Map<String, dynamic>> run(List<String> args);
  void cancel();
}

Iterable<String> codexCandidates(
  Map<String, String> env, {
  required bool windows,
}) sync* {
  final dirs = (env['PATH'] ?? '').split(windows ? ';' : ':');
  if (windows) {
    if (env['APPDATA'] case final String app) dirs.insert(0, '$app\\npm');
  } else {
    if (env['HOME'] case final String home) dirs.add('$home/.local/bin');
    dirs.addAll(['/opt/homebrew/bin', '/usr/local/bin']);
  }
  for (final dir in dirs.toSet()) {
    if (windows) {
      if (!RegExp(r'^[A-Za-z]:[\\/]').hasMatch(dir)) continue;
      for (final arch in ['x64', 'arm64']) {
        final triple = arch == 'x64' ? 'x86_64' : 'aarch64';
        final base = '$dir\\node_modules\\@openai\\codex';
        for (final prefix in [
          '$base\\node_modules\\@openai\\codex-win32-$arch',
          base,
        ]) {
          yield '$prefix\\vendor\\$triple-pc-windows-msvc\\bin\\codex.exe';
        }
      }
      yield '$dir\\codex.exe';
    } else if (dir.startsWith('/')) {
      yield '$dir/codex';
    }
  }
}

final class LocalCodexCli implements CodexCli {
  Process? _process;
  bool _closed = false;
  String? _executable;

  static String _resolve() {
    for (final path in codexCandidates(
      Platform.environment,
      windows: Platform.isWindows,
    )) {
      final file = File(path);
      if (!file.existsSync()) continue;
      if (FileSystemEntity.identicalSync(
        file.parent.path,
        Directory.current.path,
      ))
        continue;
      return path;
    }
    throw CodexFailure.missing;
  }

  @override
  void cancel() {
    _closed = true;
    _process?.kill(ProcessSignal.sigkill);
  }

  @override
  Future<Map<String, dynamic>> run(List<String> args) async {
    if (_closed) throw CodexFailure.cli;
    final p = await Process.start(_executable ??= _resolve(), [
      ...args,
      '--json',
    ]);
    _process = p;
    if (_closed) p.kill(ProcessSignal.sigkill);
    unawaited(p.stdin.close().catchError((Object _) {}));
    final bytes = BytesBuilder(copy: false);
    final result = Completer<Map<String, dynamic>>();
    void fail([Object? _]) {
      if (!result.isCompleted) {
        p.kill(ProcessSignal.sigkill);
        result.completeError(CodexFailure.cli);
      }
    }

    final stdoutDone = Completer<void>();
    final output = p.stdout.listen(
      (chunk) {
        if (result.isCompleted) return;
        if (bytes.length + chunk.length > 4 * 1024 * 1024) {
          fail();
          return;
        }
        bytes.add(chunk);
      },
      onDone: stdoutDone.complete,
      onError: fail,
    );
    final errors = p.stderr.listen((_) {}, onError: fail);
    unawaited(
      (p.exitCode, stdoutDone.future).wait
          .then((values) {
            if (result.isCompleted) return;
            if (values.$1 != 0) {
              fail();
              return;
            }
            result.complete(
              jsonDecode(utf8.decode(bytes.takeBytes()))
                  as Map<String, dynamic>,
            );
          })
          .catchError(fail),
    );
    try {
      return await result.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => throw CodexFailure.timeout,
      );
    } finally {
      if (!result.isCompleted || !stdoutDone.isCompleted) {
        p.kill(ProcessSignal.sigkill);
      }
      _process = null;
      await output.cancel();
      await errors.cancel();
    }
  }
}
