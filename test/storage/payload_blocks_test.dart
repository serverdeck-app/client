import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/storage/payload_blocks.dart';
import 'package:serverdeck/storage/records.dart';

void main() {
  for (final field in ['entries', 'points']) {
    test('$field preserves inline data, order and unchanged middle blocks', () {
      final blocks = <int, PayloadBlock>{};
      var next = 0;
      final storage = PayloadBlocks('a', field, () => blocks.values.toList(), (
        b,
      ) {
        b.id = ++next;
        blocks[b.id] = b;
        return b.id;
      }, (ids) => ids.forEach(blocks.remove));
      String payload(List<int> times) => jsonEncode({
        'version': 1,
        if (field == 'entries') 'checkpoint': {'cursor': 'ok'},
        field: [
          for (final time in times)
            if (field == 'entries')
              {'receivedAt': time, 'text': 'тест🚀'}
            else
              [time, 'session', null, 42.0, 98.0],
        ],
      });
      final first = payload([0, 60000, 120000]);
      expect(storage.expand(first), first);
      final stored = storage.store(first);
      expect(storage.expand(stored), first);
      expect(storage.store(first), stored);
      expect(next, 3);
      final second = payload([60000, 120000, 125000]);
      final updated = storage.store(second);
      expect(next, 4);
      expect(blocks.keys, orderedEquals([2, 4]));
      expect(storage.expand(updated), second);
      blocks[2]!.owner = 'foreign';
      expect(() => storage.expand(updated), throwsFormatException);
      blocks[2]!.owner = 'a';
      expect(storage.store(payload([])), payload([]));
      expect(blocks, isEmpty);
      expect(() => storage.expand(updated), throwsFormatException);
    });
  }
  test('nonfinite JSON in one source reports a local format error', () {
    PayloadBlocks source(String name, String rows) => PayloadBlocks(
      name,
      'entries',
      () => [
        PayloadBlock()
          ..owner = name
          ..id = 1
          ..rows = rows,
      ],
      (_) => fail('unexpected insert'),
      (_) => fail('unexpected delete'),
    );
    const header = 'blocks1:{"entries":[1]}';
    final broken = source('j:a', '[{"receivedAt":1e999}]');
    final good = source('j:b', '[{"receivedAt":42}]');
    expect(() => broken.expand(header), throwsFormatException);
    expect(good.expand(header), '{"entries":[{"receivedAt":42}]}');
  });

  test('large simultaneous journal burst splits by UTF-8 bytes', () {
    final blocks = <PayloadBlock>[];
    final storage = PayloadBlocks('j', 'entries', () => blocks, (b) {
      blocks.add(b);
      return b.id = blocks.length;
    }, (_) => fail('unexpected delete'));
    final input = jsonEncode({
      'entries': [
        for (var i = 0; i < 5; i++)
          {'receivedAt': 0, 'text': 'ж' * 8000, 'id': i},
      ],
    });
    expect(storage.expand(storage.store(input)), input);
    expect(blocks, hasLength(3));
    expect(
      () => storage.expand('blocks1:{"entries":[1,1]}'),
      throwsFormatException,
    );
    expect(
      () => storage.expand('blocks1:{"entries":null}'),
      throwsFormatException,
    );
  });
}
