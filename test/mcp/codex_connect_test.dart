import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/grant_owner.dart';
import 'package:serverdeck/mcp/codex_connect.dart';

import '../fixtures/feature_harness.dart';

void main() {
  late FeatureHarness h;
  late Directory inbox;
  late CodexConnect connection;
  late List<(bool, bool)> prompts;
  late bool allow;
  setUp(() {
    h = FeatureHarness();
    inbox = Directory.systemTemp.createTempSync('codex inbox ');
    prompts = [];
    allow = true;
    connection = CodexConnect(inbox, h.grants, h.actors.ui, (
      enable,
      renew,
      live,
    ) async {
      prompts.add((enable, renew));
      return allow;
    });
  });
  tearDown(() async {
    connection.dispose();
    await h.dispose();
    inbox.deleteSync(recursive: true);
  });
  Future<McpConfiguration?> request() => connection.authorize(() => true);
  test('one confirmation enables MCP, ignores manual clients and reuses the dedicated grant', () async {
    final other = await h.grants.issue(
      h.actors.ui,
      'Плагин ServerDeck для Codex',
      confirmed: true,
    );
    final first = (await request())!;
    expect(first.clientId, isNot(other.clientId));
    expect(h.transport.enabled, isTrue);
    expect((await request())!.clientId, first.clientId);
    expect(prompts, [(true, false)]);
    expect(
      (await h.grants.list(h.actors.ui))
          .where((g) => g.codexPlugin)
          .single
          .clientId,
      first.clientId,
    );
    await expectLater(
      h.grants.issueCodex(h.actors.ui, confirmed: true),
      throwsA(anything),
    );
    await h.grants.revoke(h.actors.ui, first.clientId, confirmed: true);
    allow = false;
    expect(await request(), isNull);
    expect(prompts.last, (false, false));
    expect(h.transport.files.containsKey(first.clientId), isFalse);
    expect(await request(), isNull);
    expect(prompts.length, 2);
  });
  test('expiry renews only with approval even after expiry cleanup', () async {
    final id = (await request())!.clientId;
    h.clock.utc += GrantOwner.lifetimeMs;
    await h.grants.expireClient(id, 1);
    await featureTurns();
    expect((await request())!.clientId, id);
    expect(prompts.last, (false, true));
    expect(h.transport.files[id]!.$1, 2);
    await h.grants.setEnabled(h.actors.ui, false);
    allow = false;
    expect(await request(), isNull);
    expect(h.grants.enabled, isFalse);
  });
  test('decline does not enable MCP or create a credential', () async {
    allow = false;
    expect(await request(), isNull);
    expect(h.grants.enabled, isFalse);
    expect(await h.grants.list(h.actors.ui), isEmpty);
  });
  test('stale consent cannot authorize after requester leaves', () async {
    var live = true;
    final client = CodexConnect(inbox, h.grants, h.actors.ui, (a, b, c) async {
      live = false;
      return true;
    });
    expect(await client.authorize(() => live), isNull);
    expect(h.grants.enabled, isFalse);
    client.dispose();
  });
  test('simultaneous launches share a decision, stale and malformed files are ignored', () async {
    File ask(String name) => File('${inbox.path}/ask-$name')..createSync();
    final a = ask('a' * 32),
        b = ask('B' * 20),
        stale = ask('c' * 32),
        malformed = ask('wrong');
    stale.setLastModifiedSync(
      DateTime.now().subtract(const Duration(seconds: 15)),
    );
    final hold = Completer<bool>();
    var count = 0;
    final client = CodexConnect(inbox, h.grants, h.actors.ui, (a, b, c) {
      count++;
      return hold.future;
    });
    final first = client.poll();
    await client.poll();
    hold.complete(true);
    await first;
    expect(count, 1);
    final id = (await h.grants.list(h.actors.ui)).single.clientId;
    for (final file in [a, b]) {
      expect(
        File('${file.path}.reply').readAsStringSync().split('\n').first,
        id,
      );
    }
    for (final file in [stale, malformed]) {
      expect(File('${file.path}.reply').existsSync(), isFalse);
    }
    client.dispose();
  });
}
