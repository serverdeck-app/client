import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/app_operations.dart';
import 'package:serverdeck/domain/models.dart';

import '../fixtures/feature_harness.dart';

void main() {
  test(
    'clock-only grant checks preserve sync revision, rollback invalidates it',
    () async {
      final h = FeatureHarness();
      try {
        final g = await h.grants.issue(h.actors.ui, 'A', confirmed: true);
        await h.grants.setEnabled(h.actors.ui, true);
        final a = h.actors.mcp(clientId: g.clientId, grantVersion: 1);
        final before = h.repository.state.settings.dataRevision;
        final epoch = h.repository.state.security.authorizationEpoch;
        for (var i = 0; i < 3; i++) {
          h.clock.utc += 1000;
          await h.grants.list(h.actors.ui);
          await h.grants.authorize(a, AuthorizationPoint.admission);
          expect(h.repository.state.settings.dataRevision, before);
          expect(h.repository.state.security.minimumClockUtc, h.clock.utc);
          expect(h.repository.state.security.lastAuthorizationUtc, h.clock.utc);
        }
        h.clock.utc--;
        await h.grants.list(h.actors.ui);
        expect(h.repository.state.security.authorizationEpoch, epoch + 1);
        expect(h.repository.state.settings.dataRevision, before + 1);
        expect(
          () => h.grants.isAuthorizedNow(a),
          throwsA(featureFailure(FailureCode.accessRevoked)),
        );
      } finally {
        await h.dispose();
      }
    },
  );
  test(
    'operation consent for an old grant cannot revoke its replacement',
    () async {
      final h = FeatureHarness();
      try {
        final original = await h.grants.issue(
          h.actors.ui,
          'First',
          confirmed: true,
        );
        await h.grants.setEnabled(h.actors.ui, true);
        final replacement = await h.grants.rotate(
          h.actors.ui,
          original.clientId,
          confirmed: true,
        );
        await expectLater(
          h.grants.revoke(
            h.actors.ui,
            original.clientId,
            confirmed: true,
            expectedVersion: original.version,
          ),
          throwsA(featureFailure(FailureCode.conflict)),
        );
        expect(
          h.grants.isAuthorizedNow(
            h.actors.mcp(
              clientId: original.clientId,
              grantVersion: replacement.version,
            ),
          ),
          isTrue,
        );
      } finally {
        await h.dispose();
      }
    },
  );
  test('snapshot restart preserves clock revocation and only explicit rotation restores one client', () async {
    final h = FeatureHarness();
    FeatureHarness? restored;
    try {
      final a = await h.grants.issue(h.actors.ui, 'A', confirmed: true),
          b = await h.grants.issue(h.actors.ui, 'B', confirmed: true);
      final snapshot = h.repository.state.clone();
      restored = FeatureHarness(epoch: 9001)..repository.state = snapshot;
      restored.clock.utc = snapshot.security.minimumClockUtc - 1;
      await restored.grants.initialize();
      await restored.grants.setEnabled(restored.actors.ui, true);
      expect(
        restored.repository.state.security.authorizationEpoch,
        snapshot.security.authorizationEpoch + 1,
      );
      final old = restored.actors.mcp(clientId: b.clientId, grantVersion: 1);
      await expectLater(
        restored.grants.authorize(old, AuthorizationPoint.admission),
        throwsA(featureFailure(FailureCode.accessRevoked)),
      );
      await restored.grants.rotate(
        restored.actors.ui,
        a.clientId,
        confirmed: true,
      );
      expect(
        restored.grants.isAuthorizedNow(
          restored.actors.mcp(clientId: a.clientId, grantVersion: 2),
        ),
        isTrue,
      );
      expect(
        () => restored!.grants.isAuthorizedNow(old),
        throwsA(featureFailure(FailureCode.accessRevoked)),
      );
    } finally {
      await restored?.dispose();
      await h.dispose();
    }
  });
  test('revocation at a common gate effect boundary aborts without a side effect', () async {
    final h = FeatureHarness();
    try {
      final g = await h.grants.issue(h.actors.ui, 'A', confirmed: true);
      await h.grants.setEnabled(h.actors.ui, true);
      final actor = h.actors.mcp(clientId: g.clientId, grantVersion: 1);
      var effects = 0;
      final result = await h.gate.submit(actor, (ctx) {
        // Synthetic canonical record transition stands for a completed durable
        // revocation while the private command was preparing outside its effect.
        h.repository.state.grants[g.clientId]!.revokedAt = h.clock.utc;
        return ctx.linearize(() {
          effects++;
          return const ConnectionView(state: ConnectionState.disconnected);
        });
      });
      expect(result.error?.code, FailureCode.accessRevoked);
      expect(effects, 0);
    } finally {
      await h.dispose();
    }
  });
}
