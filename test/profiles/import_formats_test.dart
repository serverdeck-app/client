import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/profiles/import_formats.dart';
import 'package:serverdeck/runtime/platform_ports.dart';

const header = 'displayName,host,port,username';
List<ImportCandidate> csv(String text) =>
    parseImportFile(CatalogImportSource.csv, utf8.encode(text));
List<ImportCandidate> ssh(String text) =>
    parseImportFile(CatalogImportSource.openSsh, utf8.encode(text));
Matcher failure(ImportFailureKind reason, [int? line]) => isA<ImportFailure>()
    .having((e) => e.reason, 'reason', reason)
    .having((e) => e.line, 'line', line);

PuttySession session({
  String? name = 'Dev Box',
  String? protocol = 'ssh',
  String? host = 'dev.EXAMPLE.',
  int? port = 22,
  String? user = '',
  int? proxy = 0,
  int? family = 0,
  bool logHostEmpty = true,
  bool preConnectEmpty = true,
}) => PuttySession(
  displayName: name,
  protocol: protocol,
  host: host,
  port: port,
  username: user,
  proxyMethod: proxy,
  addressFamily: family,
  logHostEmpty: logHostEmpty,
  preConnectEmpty: preConnectEmpty,
);

void main() {
  test('CSV strict header, CRLF, BOM, quoted fields and optional values', () {
    final rows = csv(
      '\ufeff$header\r\n\r\n"Москва, 1",[2001:db8::1],,root\r\n'
      '"  a""b ",a,0,\n=1+2,HOST.,00022,Admin',
    );
    expect(rows.map((e) => e.sourceIndex), [1, 2, 3]);
    expect(rows.first.displayName, 'Москва, 1');
    expect(rows.first.host, '[2001:db8::1]');
    expect(rows.first.normalizedHost, '2001:db8::1');
    expect(rows.first.username, 'root');
    expect(rows.first.port, isNull);
    expect(rows.first.errors, isEmpty);
    expect(rows[1].displayName, 'a"b');
    expect(rows[1].username, isNull);
    expect(rows[1].port, isNull);
    expect(rows[1].errors.single.field, ImportField.port);
    expect(rows.last.displayName, '=1+2');
    expect(rows.last.port, 22);
    expect(rows.last.username, 'Admin');
    expect(rows.last.normalizedHost, 'host');
    expect(csv('$header\n\n'), isEmpty);
  });

  test(
    'CSV structural error discards earlier candidates, safe physical line',
    () {
      for (final text in ['', '\n$header', '$header ', '\ufeff\ufeff$header']) {
        expect(() => csv(text), throwsA(isA<ImportFailure>()));
      }
      for (final bad in [
        'a,b,',
        'a,b,,,',
        'a,"b"z,,',
        'a,"b,,',
        'a,x"y,,',
        '"hidden\nvalue",host,,',
        'a,b,1,r\ra,b,,',
        'a,\x00,,',
      ]) {
        try {
          csv('$header\nprivate,box,,\n$bad');
          fail('must reject source');
        } on ImportFailure catch (e) {
          expect(e.line, 3);
          expect(e.message, isNot(contains('private')));
          expect(e.message, isNot(contains('hidden')));
          expect(e.toString(), isNot(contains('box')));
        }
      }
      expect(
        () => parseImportFile(
          CatalogImportSource.csv,
          Uint8List.fromList([...utf8.encode('$header\n'), 0xc3, 0x28]),
        ),
        throwsA(failure(ImportFailureKind.encoding, 2)),
      );
    },
  );

  test('invalid fields are blank with a separate safe reason per field', () {
    for (final port in ['-1', '+2', '1 ', '65536', '000022', '６']) {
      final row = csv('$header\n \t , ssh://hidden,$port, user').single;
      expect(row.displayName, isEmpty);
      expect(row.host, isEmpty);
      expect(row.port, isNull);
      expect(row.username, isNull);
      expect(
        row.errors.map((e) => e.field),
        unorderedEquals([
          ImportField.displayName,
          ImportField.host,
          ImportField.port,
          ImportField.username,
        ]),
      );
      for (final error in row.errors) {
        expect(error.message, contains('1'));
        expect(error.message, isNot(contains('hidden')));
        expect(error.message, isNot(contains('user')));
      }
    }
    final row = csv('$header\n\u202eX,h,65535,user\u200e').single;
    expect(row.errors, hasLength(2));
    expect(row.port, 65535);
    expect(
      csv('$header\n${'😀' * 100},box,1,${'a' * 255}').single.errors,
      isEmpty,
    );
    expect(
      csv('$header\n${'😀' * 101},box,1,${'a' * 256}').single.errors,
      hasLength(2),
    );
  });

  test('exact file, physical line in bytes and candidate limits', () {
    final mib = '#${'а' * 4095}\n' * 128;
    expect(utf8.encode(mib), hasLength(1048576));
    expect(ssh(mib), isEmpty);
    expect(() => ssh('$mib\n'), throwsA(failure(ImportFailureKind.bytes)));
    expect(ssh('#x${'а' * 4095}\r\n'), isEmpty);
    expect(
      () => ssh('#xx${'а' * 4095}\n'),
      throwsA(failure(ImportFailureKind.lineBytes, 1)),
    );
    final rows = '$header\n${'a,b,0,\n' * 500}';
    expect(csv(rows), hasLength(500));
    expect(
      () => csv('${rows}a,b,,'),
      throwsA(failure(ImportFailureKind.rows, 502)),
    );
    final aliases = List.generate(500, (i) => 'Host h$i\n').join();
    expect(ssh('${aliases}Host h1\n'), hasLength(500));
    expect(
      () => ssh('${aliases}Host new'),
      throwsA(failure(ImportFailureKind.rows, 501)),
    );
  });

  test('OpenSSH alias order, wildcards, first match and direct route', () {
    final rows = ssh(
      'Host web\n HostName Web.Example.\n Port 2222\n'
      'Host *\nPort 22\nUser Admin\nHost db\nProxyJump web\nProxyCommand hidden\n',
    );
    expect(rows, hasLength(2));
    expect(rows.first.displayName, 'web');
    expect(rows.first.normalizedHost, 'web.example');
    expect(rows.first.port, 2222);
    expect(rows.first.username, 'Admin');
    expect(rows.first.errors, isEmpty);
    expect(rows.last.host, 'db');
    expect(rows.last.port, 22);
    expect(rows.last.username, 'Admin');
    expect(rows.last.errors.single.message, isNot(contains('hidden')));
  });

  test('OpenSSH exact spelling prevents cross-section leakage', () {
    final rows = ssh(
      'Host Prod\nHostName a.example\n'
      'Host prod\nHostName b.example\nUser deploy\n',
    );
    expect(rows.map((r) => r.displayName), ['Prod', 'prod']);
    expect(rows.map((r) => r.host), ['a.example', 'b.example']);
    expect(rows.map((r) => r.username), [null, 'deploy']);
    expect(rows.map((r) => r.port), [null, null]);
  });

  test('OpenSSH global, multiple aliases, repeat sections and comments', () {
    final rows = ssh(
      'PoRT = "2222"\t# trailing\n'
      'Host=web  DB web\nUser "a#b"# comment\n'
      'IdentityFile "/hidden dir"\nIdentitiesOnly yes\n'
      'Host *\nUser other\nPort 2200\n'
      'Host DB api\nHostname srv\nUser final\n# ignored\\\n',
    );
    expect(rows.map((r) => r.displayName), ['web', 'DB', 'api']);
    expect(rows.map((r) => r.host), ['web', 'srv', 'srv']);
    expect(rows.map((r) => r.username), ['a#b', 'a#b', 'other']);
    expect(rows.map((r) => r.port), [2222, 2222, 2222]);
    for (final row in rows.take(2)) {
      expect(row.warnings.single.message, isNot(contains('hidden')));
      expect(row.errors, isEmpty);
    }
    expect(rows.last.warnings, isEmpty);
    expect(ssh('Host *\nUser someone'), isEmpty);
  });

  test('unsupported routes and nonliteral values block affected rows only', () {
    for (final directive in [
      'ProxyJump x',
      'ProxyCommand x',
      'HostKeyAlias x',
      'Unknown x',
      'Hostname %h',
      r'Hostname $X',
      'User `cmd`',
      'Port',
      'User ""',
      'User x y',
    ]) {
      final rows = ssh('Host a\n$directive\nHost b\n');
      expect(rows.first.errors, isNotEmpty);
      expect(rows.last.errors, isEmpty);
    }
    expect(
      ssh('HostKeyAlias hidden\nHost a b').every((r) => r.errors.isNotEmpty),
      isTrue,
    );
    expect(
      ssh('Host a b\nHost *\nProxyJump hidden')
          .every((r) => r.errors.isNotEmpty),
      isTrue,
    );
  });

  test(
    'OpenSSH malformed syntax or prohibited sections reject entire input',
    () {
      for (final bad in [
        'Host',
        'Host * a',
        'Host !b',
        'Host f*',
        'Host a?',
        'User==root',
        'Port = =22',
        'Host "a"b',
        'Host a"b"',
        'Host "a',
        r'Host a\b',
        'User x\\',
        'User "ab"c',
        'Include hidden',
        'mATch exec anything',
      ]) {
        expect(
          () => ssh('Host valid\n$bad'),
          throwsA(failure(ImportFailureKind.ssh, 2)),
          reason: bad,
        );
      }
    },
  );

  test('PuTTY accepts direct SSH only, validates all policy flags', () {
    final input = [
      session(),
      session(user: 'Root', port: 65535),
      session(proxy: 1),
      session(family: 1),
      session(protocol: 'telnet'),
      session(name: null),
      session(port: null),
      session(user: null),
      session(host: null),
      session(port: 0),
      session(logHostEmpty: false),
      session(preConnectEmpty: false),
      session(proxy: null),
      session(family: null),
      session(protocol: null),
      session(user: 'a b'),
    ];
    final rows = parsePuttySessions(input);
    expect(rows.first.displayName, 'Dev Box');
    expect(rows.first.username, isNull);
    expect(rows.first.normalizedHost, 'dev.example');
    expect(rows[1].username, 'Root');
    expect(
      rows.take(2).every((e) => e.errors.isEmpty && e.warnings.length == 1),
      isTrue,
    );
    expect(
      rows.skip(2).every((e) => e.errors.isNotEmpty && e.warnings.isEmpty),
      isTrue,
    );
    expect(rows[5].displayName, isEmpty);
    expect(rows[8].host, isEmpty);
    expect(
      () => parsePuttySessions(List.filled(501, session())),
      throwsA(isA<ImportFailure>()),
    );
  });
}
