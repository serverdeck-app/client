import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/models.dart';
import 'package:serverdeck/files/sftp_port.dart';

import 'config_owner_test.dart' show testCard;
import 'test_server.dart';

void main() {
  test('configuration marker reaches only the in-memory preview', () async {
    const marker = 'private-config-019';
    final server = TestServer(), h = server.host;
    h.card = testCard();
    final owner = h.owner();
    addTearDown(owner.dispose);
    final console = <String>[];
    server.files['/home/conf'] = Uint8List.fromList(utf8.encode(marker));
    final result = await runZoned(
      () => owner.enter(h.profile, config: ConfigLink(h.card!, '/home/conf')),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, line) => console.add(line),
      ),
    );
    expect(result.outcome, FileOutcome.ok);
    expect(owner.preview!.text, marker);
    expect(console, isEmpty);
    expect(h.local.events, isEmpty);
    expect(server.applied, 0);
    expect(jsonEncode(h.card!.toJson()), isNot(contains(marker)));
    expect(jsonEncode(h.profile.toJson()), isNot(contains(marker)));
    expect([
      result.issue,
      result.documentName,
      result.temporaryPath,
    ], everyElement(isNull));
    expect(server.calls.join(' '), isNot(contains(marker)));
    h.session = null;
    h.changed();
    expect(owner.preview, isNull);
    expect(owner.directory, isNull);
    expect(owner.result?.documentName, isNull);
    expect(owner.result?.temporaryPath, isNull);
  });

  // Preview has no outbound store, diagnostic sink, MCP tool or sync writer.
  // Guard that boundary directly instead of adding fake sinks to production.
  test(
    'file manager has no dependency on persistence, diagnostics, MCP or sync',
    () {
      final dependencies = RegExp(
        r'''^(?:import|export)\s+['"]([^'"]+)['"]''',
        multiLine: true,
      );
      final sensitive = RegExp(
        r'(?:^|/)(?:mcp|storage|sync|journals)/|local_diagnostics\.dart|^dart:(?:io|developer)$',
      );
      for (final file in Directory(
        'lib/files',
      ).listSync().whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final code = file.readAsStringSync();
        for (final match in dependencies.allMatches(code)) {
          expect(match[1], isNot(matches(sensitive)), reason: file.path);
        }
        expect(
          code,
          isNot(
            matches(
              RegExp(
                r'\b(?:debugPrint|print|Clipboard\.setData|LocalDiagnostics|OperationStore)\s*\(',
              ),
            ),
          ),
          reason: file.path,
        );
      }
      for (final name in ['mcp', 'storage', 'sync', 'journals']) {
        for (final file
            in Directory('lib/$name')
                .listSync(recursive: true)
                .whereType<File>()
                .where((f) => f.path.endsWith('.dart'))) {
          for (final match in dependencies.allMatches(
            file.readAsStringSync(),
          )) {
            expect(match[1], isNot(contains('/files/')), reason: file.path);
          }
        }
      }
    },
  );
}
