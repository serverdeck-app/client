import '../operations/operation_store.dart';
import '../runtime/owned_work.dart';

/// Session-only adapter. The router receives neither a desktop file owner
/// nor a local picker, file path, clipboard or active UI document.
final class SftpTools {
  SftpTools(this._dispatch, this.close, this._issue);
  final Future<Map<String, dynamic>> Function(
    String,
    Map<String, dynamic>,
    void Function(void Function()),
    WorkCancellation?,
  )
  _dispatch;
  final void Function() close;
  final String Function(Object) _issue;
  Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> args,
    void Function(void Function()) guard,
    WorkCancellation? signal,
  ) async {
    try {
      return await _dispatch(name, args, guard, signal);
    } catch (error) {
      throw OperationException(_issue(error));
    }
  }
}
