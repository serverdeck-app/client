import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/sftp_port.dart';
import 'package:serverdeck/software/software_models.dart';
import 'package:serverdeck/storage/records.dart';

import 'fakes.dart';
import 'test_server.dart';

SoftwareCardView testCard({
  int revision = 1,
  String path = '/home/conf',
  String user = 'ops',
}) => SoftwareCardView(
  SoftwareCardRecord()
    ..softwareId = fileId(7)
    ..profileId = fileId(2)
    ..endpointId = fileId(3)
    ..host = 'example.com'
    ..username = user
    ..port = 22
    ..revision = revision
    ..name = 'Agent'
    ..configPaths = [path]
    ..createdAt = 1
    ..updatedAt = 1,
  currentTarget: true,
);
void main() {
  for (final removed in [true, false]) {
    test('card source lost while reading, deleted=$removed', () async {
      final s = TestServer(), h = s.host;
      final owner = h.owner();
      addTearDown(owner.dispose);
      h.profile = testProfile(host: 'EXAMPLE.com.');
      h.card = testCard();
      s.files['/home/conf'] = Uint8List.fromList([97]);
      s.beforeRead = Completer<void>();
      final action = owner.enter(
        h.profile,
        config: ConfigLink(h.card!, '/home/conf'),
      );
      await tick();
      expect(s.calls, contains('read'));
      h.card = removed ? null : testCard(revision: 2);
      h.changed();
      expect((await action).issue, 'STALE');
      s.beforeRead!.complete();
      await tick();
      expect(owner.preview, isNull);
      expect(h.local.events, isEmpty);
    });
  }
  test(
    'mismatched card never opens a lease, directory becomes independent',
    () async {
      final s = TestServer(), h = s.host;
      final owner = h.owner();
      addTearDown(owner.dispose);
      h.card = testCard(user: 'OPS');
      await owner.enter(h.profile, config: ConfigLink(h.card!, '/home/conf'));
      expect(h.leases, isEmpty);
      h.card = testCard(path: '/home');
      expect(
        (await owner.enter(
          h.profile,
          config: ConfigLink(h.card!, '/home'),
        )).outcome,
        FileOutcome.ok,
      );
      h.card = null;
      h.changed();
      expect(owner.directory!.path, '/home');
    },
  );
}
