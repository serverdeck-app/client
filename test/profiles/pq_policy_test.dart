import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/models.dart';

import '../fixtures/profile_harness.dart';

void main() {
  late ProfileHarness h;
  setUp(() => h = ProfileHarness());
  tearDown(() => h.dispose());

  test(
    'existing/default profile is strict; UI policy changes close and fence',
    () async {
      final id = (await h.create()).value!.entityId;
      expect(h.repository.state.profiles[id]!.allowClassicalSsh, isFalse);
      final result = await h.owner.updateProfile(
        h.actors.ui,
        id,
        const ProfilePatch(allowClassicalSsh: true),
        expectedRevision: 1,
        mutationId: 'allow-classical',
      );
      expect(result.ok, isTrue);
      final p = h.repository.state.profiles[id]!;
      expect(p.allowClassicalSsh, isTrue);
      expect(p.connectionRevision, 2);
      expect(h.connections.closeCalls, 1);
      expect(
        (await h.owner.getProfile(
          h.actors.ui,
          id,
        )).value!.profile.allowClassicalSsh,
        isTrue,
      );
      final replay = await h.owner.updateProfile(
        h.actors.ui,
        id,
        const ProfilePatch(allowClassicalSsh: true),
        expectedRevision: 1,
        mutationId: 'allow-classical',
      );
      expect(replay.value!.replayed, isTrue);
      expect(h.connections.closeCalls, 1);
      final changedReplay = await h.owner.updateProfile(
        h.actors.ui,
        id,
        const ProfilePatch(allowClassicalSsh: false),
        expectedRevision: 1,
        mutationId: 'allow-classical',
      );
      expect(changedReplay.error!.code, FailureCode.conflict);
      expect(h.repository.state.profiles[id]!.allowClassicalSsh, isTrue);
      final revoked = await h.owner.updateProfile(
        h.actors.ui,
        id,
        const ProfilePatch(allowClassicalSsh: false),
        expectedRevision: 2,
        mutationId: 'require-hybrid',
      );
      expect(revoked.ok, isTrue);
      expect(h.repository.state.profiles[id]!.allowClassicalSsh, isFalse);
      expect(h.repository.state.profiles[id]!.connectionRevision, 3);
      expect(h.connections.closeCalls, 2);
    },
  );

  test(
    'MCP/direct non-UI cannot authorize even a valid profile patch',
    () async {
      final id = (await h.create()).value!.entityId;
      for (final allow in [true, false]) {
        final result = await h.owner.updateProfile(
          h.mcp,
          id,
          ProfilePatch(allowClassicalSsh: allow),
          expectedRevision: 1,
          mutationId: 'mcp-$allow',
        );
        expect(result.error!.code, FailureCode.invalidArgument);
      }
      expect(h.connections.closeCalls, 0);
      expect(h.repository.state.profiles[id]!.profileRevision, 1);
      expect(h.repository.state.profiles[id]!.allowClassicalSsh, isFalse);
    },
  );

  for (final patch in [
    const ProfilePatch(host: 'new.example.test', allowClassicalSsh: true),
    const ProfilePatch(port: 2222, allowClassicalSsh: true),
    const ProfilePatch(username: 'other', allowClassicalSsh: true),
  ]) {
    test('endpoint/username change clears local exception despite same patch opt-in', () async {
      final id = (await h.create()).value!.entityId;
      expect(
        (await h.owner.updateProfile(
          h.actors.ui,
          id,
          const ProfilePatch(allowClassicalSsh: true),
          expectedRevision: 1,
          mutationId: 'allow',
        )).ok,
        isTrue,
      );
      expect(
        (await h.owner.updateProfile(
          h.actors.ui,
          id,
          patch,
          expectedRevision: 2,
          mutationId: 'binding',
        )).ok,
        isTrue,
      );
      expect(h.repository.state.profiles[id]!.allowClassicalSsh, isFalse);
    });
  }

  test('rename preserves exception; stale and failed-close mutations cannot weaken policy', () async {
    final id = (await h.create()).value!.entityId;
    h.connections.failClose = true;
    final failed = await h.owner.updateProfile(
      h.actors.ui,
      id,
      const ProfilePatch(allowClassicalSsh: true),
      expectedRevision: 1,
      mutationId: 'failed',
    );
    expect(failed.error!.code, FailureCode.cleanupRequired);
    expect(h.repository.state.profiles[id]!.allowClassicalSsh, isFalse);
    h.connections.failClose = false;
    h.connections.quarantine.clear();
    expect(
      (await h.owner.updateProfile(
        h.actors.ui,
        id,
        const ProfilePatch(allowClassicalSsh: true),
        expectedRevision: 1,
        mutationId: 'allow',
      )).ok,
      isTrue,
    );
    expect(
      (await h.owner.updateProfile(
        h.actors.ui,
        id,
        const ProfilePatch(displayName: 'Renamed'),
        expectedRevision: 2,
        mutationId: 'rename',
      )).ok,
      isTrue,
    );
    expect(h.repository.state.profiles[id]!.allowClassicalSsh, isTrue);
    final stale = await h.owner.updateProfile(
      h.actors.ui,
      id,
      const ProfilePatch(allowClassicalSsh: false),
      expectedRevision: 2,
      mutationId: 'stale',
    );
    expect(stale.error!.code, FailureCode.conflict);
    expect(h.repository.state.profiles[id]!.allowClassicalSsh, isTrue);
  });
}
