import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/mcp/codex_bundle.dart';
import 'package:serverdeck/mcp/codex_cli.dart';
import 'package:serverdeck/mcp/codex_plugin.dart';
import 'package:serverdeck/runtime/update_activity.dart';

class FakeCodex implements CodexCli {
  String? root, version;
  bool enabled = true, confirm = true, cancelled = false;
  int adds = 0, registrations = 0, reads = 0;
  bool omitRoot = false, omitRootAfterAdd = false;
  CodexFailure? error;
  Completer<void>? wait;
  void Function()? change;
  @override
  void cancel() {
    cancelled = true;
    if (wait?.isCompleted == false) wait!.complete();
  }

  @override
  Future<Map<String, dynamic>> run(List<String> args) async {
    if (wait != null) await wait!.future;
    if (error != null) throw error!;
    switch (args) {
      case ['plugin', 'marketplace', 'list']:
        return {
          'marketplaces': [
            if (root != null)
              {
                'name': codexMarket,
                if (!omitRoot && !(omitRootAfterAdd && adds > 0)) 'root': root,
              },
          ],
        };
      case ['plugin', 'list']:
        throw CodexFailure.timeout;
      case ['plugin', 'list', '--marketplace', codexMarket]:
        if (++reads == 2) change?.call();
        return {
          'available': [
            {'pluginId': codexId, 'version': codexVersion},
          ],
          'installed': [
            if (version != null)
              {
                'pluginId': codexId,
                'installed': true,
                'enabled': enabled,
                'version': version,
              },
          ],
        };
      case ['plugin', 'marketplace', 'add', final path]:
        registrations++;
        root = path;
        return {'marketplaceName': codexMarket, 'installedRoot': root};
      case ['plugin', 'add', codexId]:
        adds++;
        if (confirm) version = codexVersion;
        return {'pluginId': codexId, 'version': codexVersion};
      default:
        throw StateError('unexpected command');
    }
  }
}

void main() {
  test('bundle publishes eight skills and refuses extra files, snapshot edits and downgrade', () {
    final path = Directory.systemTemp.createTempSync('codex plugin ');
    addTearDown(() => path.deleteSync(recursive: true));
    final root = path.path;
    final raw = File('assets/codex.json').readAsStringSync();
    final skills = (jsonDecode(raw) as Map).entries
        .where((e) => e.key.endsWith('/SKILL.md'))
        .toList();
    expect(skills, hasLength(8));
    final tools =
        jsonDecode(File('assets/mcp/tools.json').readAsStringSync())['tools']
            as List;
    for (final namespace in ['catalog', 'sftp']) {
      final skill =
          skills
                  .singleWhere(
                    (e) => e.key.endsWith(
                      '/serverdeck-${namespace == 'catalog' ? 'catalog' : 'files'}/SKILL.md',
                    ),
                  )
                  .value
              as String;
      expect(skill, contains('обновить приложение и плагин'));
      if (namespace == 'sftp') {
        expect(skill, contains('connections.get'));
        expect(skill, contains('connected'));
        expect(skill, contains('EXTERNAL_CHANGE_POSSIBLE'));
        expect(skill, isNot(contains('system.sessions')));
      }
      for (final tool in tools.where(
        (t) => t['name'].startsWith('$namespace.'),
      )) {
        expect(skill, contains(tool['name']));
      }
    }
    void write() => writeCodexBundle(root, raw);
    write();
    write();
    final index = File('$root/.agents/plugins/marketplace.json');
    final source = jsonDecode(
      index.readAsStringSync(),
    )['plugins'][0]['source']['path'];
    final dir = Directory('$root/$source');
    expect(dir.listSync(recursive: true).whereType<File>().length, 11);
    for (final windows in [false, true]) {
      final target = path.createTempSync('platform');
      final tampered = jsonDecode(raw) as Map<String, dynamic>;
      tampered['plugins/serverdeck/unexpected'] = tampered.remove(
        'plugins/serverdeck/.mcp.json',
      );
      expect(
        () => writeCodexBundle(
          target.path,
          jsonEncode(tampered),
          windows: windows,
        ),
        throwsFormatException,
      );
      expect(target.listSync(), isEmpty);
      writeCodexBundle(target.path, raw, windows: windows);
      final package = Directory('${target.path}/$source');
      final server = jsonDecode(
        File('${package.path}/.mcp.json').readAsStringSync(),
      )['mcpServers']['serverdeck'];
      expect(server['startup_timeout_sec'], 95);
      expect(server['command'], windows ? 'powershell.exe' : '/bin/sh');
      if (windows) {
        expect(server['args'].last, contains('--mcp-stdio --client'));
      } else {
        expect(server['env_vars'], [
          'DBUS_SESSION_BUS_ADDRESS',
          'XDG_RUNTIME_DIR',
        ]);
        expect(server['cwd'], '.');
        expect(server['args'], ['./launch.sh']);
      }
    }
    final extra = File(dir.path + '/hooks.json')..writeAsStringSync('{}');
    expect(write, throwsA(isA<FileSystemException>()));
    extra.deleteSync();
    index.writeAsStringSync(
      index.readAsStringSync().replaceAll(codexVersion, '9.0.1'),
    );
    expect(write, throwsA(isA<FileSystemException>()));
    expect(
      () => writeCodexBundle(
        root,
        jsonEncode({...jsonDecode(raw) as Map, '../bad': ''}),
      ),
      throwsFormatException,
    );
  });

  test(
    'discovers npm native executable without shell or relative PATH entries',
    () {
      final candidates = codexCandidates({
        'PATH': r'.;C:\npm;other',
      }, windows: true);
      expect(candidates.first, endsWith(r'bin\codex.exe'));
      expect(candidates.every((p) => p.startsWith(r'C:\npm\')), isTrue);
      expect(
        codexCandidates({'PATH': 'relative:/usr/bin'}, windows: false).first,
        '/usr/bin/codex',
      );
    },
  );

  late FakeCodex cli;
  late UpdateActivity activity;
  late CodexPlugin plugin;
  int writes = 0;
  bool storageError = false;
  setUp(() {
    cli = FakeCodex();
    activity = UpdateActivity();
    writes = 0;
    storageError = false;
    plugin = CodexPlugin(
      'data',
      cli: cli,
      activity: activity,
      publish: (_) async {
        writes++;
        if (storageError) throw const FileSystemException();
      },
    );
  });
  tearDown(() async {
    await plugin.dispose();
    activity.dispose();
  });
  test(
    'startup inspects once, absent stays absent until manual install',
    () async {
      await plugin.onReady();
      await plugin.onReady();
      expect((cli.reads, writes, cli.adds, cli.registrations), (1, 0, 0, 0));
      expect(plugin.status.value, CodexStatus.absent);
      await plugin.install();
      expect(plugin.installed, codexVersion);
    },
  );
  test(
    'managed startup upgrades once and verifies installed separately',
    () async {
      cli.root = plugin.root;
      cli.version = '0.5.0';
      cli.confirm = false;
      await Future.wait([plugin.onReady(), plugin.onReady(), plugin.install()]);
      expect(plugin.status.value, CodexStatus.failed);
      expect(plugin.installed, '0.5.0');
      expect((cli.registrations, cli.adds, writes), (0, 1, 1));
      cli.confirm = true;
      await plugin.install();
      expect(plugin.installed, '0.6.0');
      expect(plugin.status.value, CodexStatus.installed);
    },
  );
  for (final version in [null, '0.4.0', '0.5.1', codexVersion]) {
    test('startup rechecks before publication: $version', () async {
      cli.root = plugin.root;
      cli.version = '0.5.0';
      cli.change = () => cli.version = version;
      await plugin.onReady();
      expect((writes, cli.adds, cli.registrations), (0, 0, 0));
      expect(
        plugin.status.value,
        version == codexVersion ? CodexStatus.present : CodexStatus.failed,
      );
    });
  }
  for (final version in [codexVersion, '0.7.0', 'bad', null, '0.5.0']) {
    test('startup respects version and disabled state: $version', () async {
      cli.root = plugin.root;
      cli.version = version;
      cli.enabled = version != '0.5.0';
      await plugin.onReady();
      expect((writes, cli.adds, cli.registrations), (0, 0, 0));
      expect(plugin.failure, switch (version) {
        '0.7.0' => CodexFailure.newer,
        'bad' => CodexFailure.invalidVersion,
        '0.5.0' => CodexFailure.disabled,
        _ => null,
      });
    });
  }
  test('marketplace changes during publication block add', () async {
    cli.root = plugin.root;
    cli.version = '0.5.0';
    cli.change = () => cli.root = Directory('other').absolute.path;
    await plugin.onReady();
    expect(plugin.failure, CodexFailure.conflict);
    expect(cli.adds, 0);
  });
  test('matching version needs a valid registration root', () async {
    cli.root = plugin.root;
    cli.version = codexVersion;
    cli.omitRoot = true;
    await plugin.install();
    expect(plugin.failure, CodexFailure.cli);
    cli.omitRoot = false;
    for (final invalid in ['', ' ', 'relative']) {
      cli.root = invalid;
      await plugin.install();
      expect(plugin.failure, CodexFailure.cli);
    }
    expect(writes, 0);
    expect(cli.adds, 0);
  });
  test('missing root after add cannot confirm success', () async {
    cli.omitRootAfterAdd = true;
    await plugin.install();
    expect(cli.adds, 1);
    expect(plugin.status.value, CodexStatus.failed);
    expect(plugin.failure, CodexFailure.cli);
  });
  test(
    'install and verification stay local when global listing times out',
    () async {
      await plugin.install();
      expect(plugin.status.value, CodexStatus.installed);
      expect(cli.reads, 5);
      expect((cli.registrations, cli.adds), (1, 1));
    },
  );
  test('fresh install, retry and update', () async {
    await plugin.install();
    expect(plugin.status.value, CodexStatus.installed);
    await plugin.install();
    expect(plugin.status.value, CodexStatus.present);
    cli.version = '0.2.9';
    await plugin.install();
    expect(plugin.status.value, CodexStatus.installed);
    expect((cli.registrations, cli.adds, writes), (1, 2, 2));
  });
  test(
    'foreign registration, orphan, newer and disabled are not overwritten',
    () async {
      cli.root = Directory('foreign').absolute.path;
      await plugin.install();
      expect(plugin.failure, CodexFailure.conflict);
      cli.version = codexVersion;
      await plugin.install();
      expect(plugin.failure, CodexFailure.conflict);
      cli.root = null;
      cli.version = '0.1.0';
      await plugin.install();
      expect(plugin.failure, CodexFailure.conflict);
      cli.root = plugin.root;
      cli.version = '0.10.0';
      await plugin.install();
      expect(plugin.failure, CodexFailure.newer);
      cli.enabled = false;
      await plugin.install();
      expect(plugin.failure, CodexFailure.disabled);
      expect((cli.registrations, cli.adds, writes), (0, 0, 0));
    },
  );
  for (final disable in [true, false]) {
    test('recheck before add, disabled=$disable', () async {
      cli.root = plugin.root;
      cli.version = '0.1.0';
      cli.change = () {
        if (disable) {
          cli.enabled = false;
        } else {
          cli.version = '1.0.0';
        }
      };
      await plugin.install();
      expect(cli.adds, 0);
      expect(
        plugin.failure,
        disable ? CodexFailure.disabled : CodexFailure.newer,
      );
    });
  }
  test('unconfirmed add can retry without registering twice', () async {
    cli.confirm = false;
    await plugin.install();
    expect(plugin.status.value, CodexStatus.failed);
    cli.confirm = true;
    await plugin.install();
    expect(plugin.status.value, CodexStatus.installed);
    expect(cli.registrations, 1);
  });
  test('sanitized failures and update admission release', () async {
    activity.closeAdmission();
    await plugin.install();
    expect(plugin.failure, CodexFailure.busy);
    activity.resolveAdmission(true);
    for (final failure in [
      CodexFailure.timeout,
      CodexFailure.missing,
      CodexFailure.cli,
    ]) {
      cli.error = failure;
      await plugin.install();
      expect(plugin.failure, failure);
      expect(activity.blocker, isNull);
    }
    cli.error = null;
    storageError = true;
    await plugin.install();
    expect(plugin.failure, CodexFailure.storage);
    expect(cli.registrations, 0);
  });
  test('single flight, exit blocks further steps and drains', () async {
    cli.wait = Completer();
    final pending = plugin.install();
    await plugin.install();
    expect(activity.blocker, UpdateBlocker.data);
    await plugin.stopAdmission();
    await plugin.cancelPending();
    await plugin.drain();
    await pending;
    await plugin.install();
    expect(cli.cancelled, isTrue);
    expect(activity.blocker, isNull);
    expect(writes, 0);
    expect(cli.adds, 0);
  });
}
