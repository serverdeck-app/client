import 'dart:developer';

/// Durations only. Never include profile ids, commands or collected content.
Future<T> timeBackground<T>(String name, Future<T> Function() work) async {
  if (const bool.fromEnvironment('dart.vm.product')) return work();
  final task = TimelineTask()..start(name);
  try {
    return await work();
  } finally {
    task.finish();
  }
}
