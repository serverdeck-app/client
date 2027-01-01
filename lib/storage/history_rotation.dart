part of 'domain_repository.dart';

const historyCapacity = 10000;

String checkGuardKey(String checkId) => 'c/$checkId';
String operationGuardKey(String profileId, String digest) =>
    'o/$profileId/$digest';

extension HistoryRotation on DomainTransaction {
  bool isOperationPinned(OperationRecord row) {
    final id = row.checkId;
    if (id == null) return false;
    final check = updateCheck(id);
    return check != null &&
        check.endedAt == null &&
        check.stages.last.operationId == row.operationId;
  }

  // Call only for a new, validated admission, in the same write as insertion.
  // The full record and its replay guard must never both be absent.
  bool makeCheckRoom() {
    if (checkCount() < historyCapacity) return true;
    final row = oldestTerminalCheck();
    if (row == null) return false;
    retireCheck(
      row,
      HistoryGuard()
        ..identity = checkGuardKey(row.checkId)
        ..profileId = row.profileId
        ..endedAt = row.endedAt!,
    );
    final s = security;
    final previous = s.checkRotation;
    putSecurity(
      s..checkRotation = previous == null ? 1 : nextRevision(previous),
    );
    return true;
  }

  bool makeOperationRoom(SecurityState state) {
    if (operationCount() < historyCapacity) return true;
    final row = oldestEvictableOperation();
    if (row == null) return false;
    retireOperation(
      row,
      HistoryGuard()
        ..identity = operationGuardKey(row.profileId, row.keyDigest)
        ..profileId = row.profileId
        ..endedAt = row.endedAt!
        ..fingerprint = row.fingerprint
        ..targetChanged = row.targetChanged,
    );
    final previous = state.operationRotation;
    state.operationRotation = previous == null ? 1 : nextRevision(previous);
    return true;
  }
}
