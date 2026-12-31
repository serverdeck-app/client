import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/directory.dart';
import 'package:serverdeck/files/models.dart';

final _folder = SftpFileAttrs(mode: const SftpFileMode.value(0x41c0));
final _file = SftpFileAttrs(mode: const SftpFileMode.value(0x8180));
final _link = SftpFileAttrs(mode: const SftpFileMode.value(0xa1ff));
final _unknown = SftpFileAttrs();

SftpName _row(String name, [SftpFileAttrs? attrs]) =>
    SftpName(filename: name, longname: '', attr: attrs ?? _file);

Matcher _issue(String code) =>
    throwsA(isA<FileIssue>().having((e) => e.code, 'code', code));

final class _Source extends Fake implements SftpClient {
  final attrs = <String, SftpFileAttrs>{'/': _folder};
  final calls = <String>[];
  Iterable<List<SftpName>> pages = [];
  void Function()? afterClose;

  @override
  Future<SftpFileAttrs> stat(String path, {bool followLink = true}) async {
    expect(followLink, isFalse);
    calls.add('stat $path');
    return attrs[path] ?? (throw SftpStatusError(2, 'missing'));
  }

  @override
  Stream<List<SftpName>> readdir(String path) async* {
    calls.add('open $path');
    try {
      for (final page in pages) {
        calls.add('read');
        yield page;
      }
    } finally {
      calls.add('close');
      afterClose?.call();
    }
  }
}

Iterable<List<SftpName>> _pages(int count) sync* {
  yield [_row('.'), _row('..')];
  for (var start = 0; start < count; start += 100) {
    yield [
      for (var i = start; i < start + 100 && i < count; i++)
        _row(i.toString().padLeft(255, '0')),
    ];
  }
}

void main() {
  test('empty root is a verified directory with the final snapshot', () async {
    final source = _Source();
    source.afterClose = () => source.attrs['/'] = SftpFileAttrs(
      mode: _folder.mode,
      modifyTime: 9,
      accessTime: 1,
    );
    final dir = await readDirectory(source, '/');
    expect(dir.path, '/');
    expect(dir.entries, isEmpty);
    expect(dir.attrs.modifyTime, 9);
    expect(dir.attrs.size, isNull);
    expect(source.calls, ['stat /', 'open /', 'close', 'stat /']);
  });

  test(
    'all 5000 names fit, 5001 stops immediately without partial success',
    () async {
      final source = _Source()..pages = _pages(5000);
      final dir = await readDirectory(source, '/');
      expect(dir.entries.length, 5000);
      expect(dir.entries.first.name, '0' * 255);
      expect(dir.entries.last.name, '4999'.padLeft(255, '0'));
      source.calls.clear();
      source.pages = _pages(5300);
      await expectLater(readDirectory(source, '/'), _issue('LIMIT'));
      expect(source.calls.where((op) => op == 'read').length, 52);
      expect(source.calls.last, 'close');
    },
  );

  test(
    'byte sort within groups preserves normalization and unknown values',
    () async {
      final source = _Source()
        ..pages = [
          [
            _row('x/y'),
            _row('z', _folder),
            _row('b', _link),
            _row('\u{10000}'),
          ],
          [
            _row('a', _unknown),
            _row('é'),
            _row('.hidden'),
            _row('\ue000'),
            _row('e\u0301'),
            _row('A'),
            _row('a/b'),
            _row(
              'w',
              SftpFileAttrs(mode: _folder.mode, extended: {'key': 'discard'}),
            ),
          ],
        ];
      final dir = await readDirectory(source, '/');
      expect(dir.entries.map((e) => e.name), [
        'w',
        'z',
        '.hidden',
        'A',
        'e\u0301',
        'é',
        '\ue000',
        '\u{10000}',
        'a',
        'b',
        null,
        null,
      ]);
      expect(dir.entries.first.attrs.extended, isNull);
      final unknown = dir.entries[8];
      expect(unknown.type, SftpFileType.unknown);
      expect(unknown.attrs.size, isNull);
      expect(unknown.attrs.modifyTime, isNull);
      expect(dir.entries[9].available, isFalse);
      expect(dir.entries.skip(10).map((e) => e.unavailableIndex), [1, 11]);
      await expectLater(
        inspectPath(source..attrs['/a'] = _unknown, '/a'),
        _issue('UNSUPPORTED_TYPE'),
      );
      source.attrs['/a'] = _file;
      expect(
        (await inspectPath(source, '/a', expected: unknown.attrs)).isFile,
        isTrue,
      );
    },
  );

  test(
    'a valid component exceeding the full path budget has no action',
    () async {
      final source = _Source()
        ..pages = [
          [_row('a'), _row('aa')],
        ];
      var path = '';
      for (var i = 0; i < 16; ++i) {
        path += '/' + 'x' * (i == 15 ? 253 : 255);
        source.attrs[path] = _folder;
      }
      final dir = await readDirectory(source, path);
      expect(dir.entries.first.path, path + '/a');
      expect(dir.entries.last.path, isNull);
      expect(dir.entries.last.available, isFalse);
    },
  );

  test(
    'invalid input sends nothing, special or unresolved parents stop LSTAT',
    () async {
      final invalid = _Source();
      await expectLater(
        readDirectory(invalid, '/home/../root'),
        _issue('INVALID_PATH'),
      );
      expect(invalid.calls, isEmpty);
      for (final parent in [
        _file,
        _link,
        _unknown,
        SftpFileAttrs(mode: const SftpFileMode.value(0x1000)),
      ]) {
        final source = _Source()
          ..attrs['/home'] = _folder
          ..attrs['/home/u'] = parent;
        await expectLater(
          inspectPath(source, '/home/u/config'),
          _issue('UNSUPPORTED_TYPE'),
        );
        expect(source.calls, ['stat /', 'stat /home', 'stat /home/u']);
      }
    },
  );

  test(
    'directory replacement or loss during READDIR conflicts after CLOSE',
    () async {
      for (final changed in [
        _file,
        _link,
        _unknown,
        null,
        SftpFileAttrs(mode: _folder.mode, userID: 2),
      ]) {
        final source = _Source()
          ..attrs['/d'] = SftpFileAttrs(mode: _folder.mode, userID: 1);
        source.afterClose = () {
          if (changed == null) {
            source.attrs.remove('/d');
          } else {
            source.attrs['/d'] = changed;
          }
        };
        await expectLater(readDirectory(source, '/d'), _issue('CONFLICT'));
        expect(source.calls, [
          'stat /',
          'stat /d',
          'open /d',
          'close',
          'stat /',
          'stat /d',
        ]);
      }
    },
  );

  test(
    'only own creation allows changed mtime and size, never missing fields',
    () {
      SftpFileAttrs folder({
        int? time = 2,
        int? size = 8,
        int? uid = 3,
        int? gid = 4,
        int? mode = 0x41c0,
        int atime = 1,
      }) => SftpFileAttrs(
        mode: mode == null ? null : SftpFileMode.value(mode),
        userID: uid,
        groupID: gid,
        modifyTime: time,
        size: size,
        accessTime: atime,
      );
      final expected = folder();
      matchAttributes(expected, folder(atime: 2));
      for (final actual in [folder(time: 5), folder(size: 12)]) {
        expect(() => matchAttributes(expected, actual), _issue('CONFLICT'));
        matchAttributes(expected, actual, ownCreation: true);
      }
      for (final actual in [
        folder(mode: null),
        folder(uid: null),
        folder(gid: null),
        folder(time: null),
        folder(size: null),
        folder(mode: 0x41ff),
        folder(uid: 9),
        folder(gid: 9),
      ]) {
        for (final own in [true, false]) {
          expect(
            () => matchAttributes(expected, actual, ownCreation: own),
            _issue('CONFLICT'),
          );
        }
      }
    },
  );

  test('empty check ignores only raw dots and stops at first child', () async {
    final source = _Source()
      ..pages = [
        [_row('.')],
        [_row('..')],
      ];
    await requireEmpty(source, '/d');
    expect(source.calls, ['open /d', 'read', 'read', 'close']);
    for (final name in ['file', '\ufeff.', '/', '']) {
      source.calls.clear();
      source.pages = [
        [_row(name)],
        [_row('never')],
      ];
      await expectLater(requireEmpty(source, '/d'), _issue('NOT_EMPTY'));
      expect(source.calls, ['open /d', 'read', 'close']);
    }
    source.pages = [[]];
    await expectLater(requireEmpty(source, '/d'), _issue('INVALID_RESPONSE'));
  });
}
