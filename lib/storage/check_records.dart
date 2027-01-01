part of 'domain_repository.dart';

String observationKey(String profileId, String? cardId) =>
    '$profileId/${cardId ?? 'os'}';

extension CheckTransactions on DomainTransaction {
  /// Only local state transitions run here. The owner performs protection
  /// before entering the transaction. Local stops reuse existing ciphertext.
  void appendCheck(
    CheckRecord record,
    CheckStage stage, {
    bool publish = true,
    int? cardRevision,
  }) {
    if (record.endedAt != null || record.stages.length >= 8)
      throw const OperationFailure(FailureCode.conflict);
    final s = security;
    final ordinal = s.checkSequence == null
        ? 1
        : nextRevision(s.checkSequence!);
    putSecurity(s..checkSequence = ordinal);
    stage.ordinal = ordinal;
    record.stages = [...record.stages, stage];
    if (const {'recorded', 'blocked', 'unchanged'}.contains(stage.state))
      record.endedAt = stage.at;
    putCheck(record);
    if (!publish) return;
    final p = record.profileId, c = record.cardId;
    final observation = latestObservation(p, c) ?? ObservationRecord();
    putObservation(
      observation
        ..targetKey = observationKey(p, c)
        ..profileId = p
        ..cardId = c
        ..checkId = record.checkId
        ..cardRevision = cardRevision ?? record.expectedRevision
        ..ordinal = ordinal
        ..at = stage.at
        ..state = stage.state
        ..blockedReason = stage.blockedReason
        ..protectedFacts = stage.protectedFacts.toList(),
    );
  }

  void blockCheck(
    CheckRecord record,
    String reason, {
    required int at,
    bool publish = true,
  }) {
    if (record.endedAt != null) return;
    final last = record.stages.last;
    appendCheck(
      record,
      CheckStage()
        ..state = 'blocked'
        ..at = at
        ..blockedReason = reason
        ..operationId = last.operationId
        ..protectedFacts = last.protectedFacts.toList(),
      publish: publish,
    );
  }

  void cancelChecks({String? clientId, int? version, required int at}) {
    if (checkCount() == 0) return;
    for (final record in updateChecks(activeOnly: true)) {
      if (clientId != null && record.clientId != clientId ||
          version != null && record.grantVersion != version)
        continue;
      blockCheck(record, 'CANCELLED', at: at);
    }
  }

  void sweepChecks(int now) {
    final epoch = security.authorizationEpoch;
    final enabled = settings.mcpEnabled;
    for (final record in updateChecks(activeOnly: true)) {
      final grant = this.grant(record.clientId);
      if (!enabled ||
          grant == null ||
          grant.revokedAt != null ||
          grant.grantVersion != record.grantVersion ||
          grant.authorizationEpoch != epoch ||
          grant.expiresAt <= now) {
        blockCheck(record, 'CANCELLED', at: now);
      } else if (record.stages.last.at <=
          now - const Duration(hours: 2).inMilliseconds) {
        blockCheck(record, 'REPORT_TIMEOUT', at: now);
      }
    }
  }

  void invalidateChecks(String profileId, {required bool targetChanged}) {
    for (final record in updateChecks(profileId: profileId, activeOnly: true)) {
      blockCheck(
        record,
        'TARGET_CHANGED',
        at: checkNow,
        publish: !targetChanged,
      );
    }
    if (!targetChanged) return;
    for (final observation in observations(profileId)) {
      deleteObservation(observation.targetKey);
    }
  }

  void beforeCardChange(SoftwareCardRecord? old, {required bool deleting}) {
    if (old == null) return;
    final snapshot = latestObservation(old.profileId, old.softwareId);
    if (snapshot == null) return;
    final record = updateCheck(snapshot.checkId);
    if (record != null &&
        record.profileId == old.profileId &&
        record.cardId == old.softwareId &&
        record.stages.last.ordinal == snapshot.ordinal &&
        record.endedAt == null) {
      blockCheck(
        record,
        deleting ? 'CARD_DELETED' : 'CONFLICT',
        at: checkNow,
        publish: false,
      );
    }
    deleteObservation(snapshot.targetKey);
  }

  void beforeGrantChange(McpGrant value) {
    final old = grant(value.clientId);
    if (old != null &&
        (old.grantVersion != value.grantVersion ||
            old.revokedAt == null && value.revokedAt != null)) {
      cancelChecks(
        clientId: value.clientId,
        version: old.grantVersion,
        at: checkNow,
      );
    }
  }

  void beforeSecurityChange(SecurityState value) {
    final old = security;
    if (old.authorizationEpoch != value.authorizationEpoch)
      cancelChecks(at: checkNow);
    // A caller can hold a detached security snapshot while another transition
    // in the same transaction advances the history watermark.
    final latest = old.authorizationEpoch == value.authorizationEpoch
        ? old
        : security;
    if ((value.checkSequence ?? 0) < (latest.checkSequence ?? 0))
      value.checkSequence = latest.checkSequence;
    if ((value.checkRotation ?? 0) < (latest.checkRotation ?? 0))
      value.checkRotation = latest.checkRotation;
    if ((value.operationRotation ?? 0) < (latest.operationRotation ?? 0))
      value.operationRotation = latest.operationRotation;
  }
}
