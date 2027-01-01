import 'dart:async';

import 'package:dartssh2/dartssh2.dart' show SftpFileAttrs, SftpFileMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/files/files_owner.dart';
import 'package:serverdeck/files/files_view.dart';
import 'package:serverdeck/theme/brand_theme.dart';
import 'package:serverdeck/ui/deck_components.dart';

import 'test_server.dart';
import 'fakes.dart';

void main() {
  late TestServer server;
  late FilesOwner owner;
  setUp(() {
    server = TestServer();
  });
  void viewTest(String label, Future<void> Function(WidgetTester) body) {
    testWidgets(label, (tester) async {
      try {
        await body(tester);
      } finally {
        owner.cancel();
        for (final lease in server.host.leases) {
          lease.release();
        }
        await tester.pump();
        await tester.runAsync(owner.dispose);
      }
    });
  }

  Future<void> show(WidgetTester t, {bool android = false}) async {
    owner = server.host.owner(android: android);
    if (android) owner.lifecycle(AppLifecycleState.resumed);
    await owner.enter(server.host.profile);
    await t.pumpWidget(
      MaterialApp(
        theme: BrandTheme.dark,
        home: Scaffold(
          body: SingleChildScrollView(
            child: FilesView(
              owner: owner,
              profile: server.host.profile,
              onBack: owner.closePreview,
            ),
          ),
        ),
      ),
    );
    await t.pump();
  }

  DeckButton button(WidgetTester t, String label) =>
      t.widget<DeckButton>(find.widgetWithText(DeckButton, label));
  Future<void> press(WidgetTester t, String label) async {
    await button(t, label).onPressed!();
    await t.pumpAndSettle();
  }

  viewTest('agent owns the slot but the UI cannot see or cancel its action', (
    t,
  ) async {
    await show(t);
    final h = server.host;
    final actor = h.actors.mcp(clientId: fileId(10), grantVersion: 1);
    h.agent = actor;
    final agent = SftpSession(
      owner,
      actor,
      (_) async => h.profile,
      (_) async => null,
      () => true,
    );
    try {
      final target = <String, dynamic>{
        'profileId': h.profile.profileId,
        'sessionId': h.session,
      };
      final listing = await agent.call('sftp.list', {
        ...target,
        'home': true,
      }, (guard) => guard());
      final plan = await agent.call('sftp.open', {
        ...target,
        'snapshotId': listing['snapshotId'],
        'mode': 'upload',
        'size': 20,
        'name': 'private-target',
      }, (guard) => guard());
      await t.pump();
      expect(
        find.textContaining('SFTP занят операцией агента'),
        findsOneWidget,
      );
      expect(find.textContaining('private-target'), findsNothing);
      expect(find.text('Отменить'), findsNothing);
      expect(button(t, 'Обновить').onPressed, isNull);
      await agent.call('sftp.cancel', {
        'actionId': plan['actionId'],
      }, (guard) => guard());
      await t.pump();
      expect(find.textContaining('SFTP занят'), findsNothing);
      expect(button(t, 'Обновить').onPressed, isNotNull);
      expect(owner.directory!.path, '/home');
    } finally {
      agent.close();
    }
  });
  viewTest('empty folder, up, root and failed navigation preserve stale rows', (
    t,
  ) async {
    await show(t);
    expect(find.text('Папка пуста'), findsOneWidget);
    await press(t, 'На уровень вверх');
    expect(
      owner.directory!.path,
      '/',
      reason: '${owner.result?.issue} ${server.calls}',
    );
    expect(button(t, 'На уровень вверх').onPressed, isNull);
    server.deny = true;
    t.widget<DeckListItem>(find.byType(DeckListItem)).onTap!();
    await t.pumpAndSettle();
    expect(owner.directory!.path, '/');
    expect(find.textContaining('Доступ запрещён'), findsOneWidget);
    expect(t.widget<DeckListItem>(find.byType(DeckListItem)).onTap, isNull);
    server.deny = false;
    await press(t, 'Обновить');
    expect(owner.stale, isFalse);
  });
  viewTest('unconnected profile does not start SSH', (t) async {
    server.host.session = null;
    await show(t);
    expect(find.textContaining('Подключитесь'), findsOneWidget);
    expect(server.host.leases, isEmpty);
  });
  viewTest('open a hidden text file literally and return', (t) async {
    server.files['/home/.env'] = Uint8List.fromList(
      'token=fixture\r\n'.codeUnits,
    );
    await show(t);
    final entry = t.widget<DeckListItem>(find.byType(DeckListItem));
    expect(entry.title, '.env');
    entry.onTap!();
    await t.pumpAndSettle();
    expect(
      owner.preview?.text,
      'token=fixture\r\n',
      reason: '${owner.result?.issue} ${server.calls}',
    );
    final code = t.widget<DeckCode>(find.byType(DeckCode));
    expect(code.text, 'token=fixture\r\n');
    expect(code.readOnly, isTrue);
    expect(code.allowCopy, isFalse);
    expect(find.textContaining('секрет'), findsOneWidget);
    await press(t, 'К списку файлов');
    expect(find.byType(DeckCode), findsNothing);
    expect(find.text('.env'), findsOneWidget);
  });

  Future<void> start(WidgetTester t, String label) async {
    button(t, label).onPressed!();
    await t.pump();
    await t.pump();
  }

  void choose(WidgetTester t, String action) {
    t
        .widget<PopupMenuButton<String>>(find.byType(PopupMenuButton<String>))
        .onSelected!(action);
  }

  viewTest(
    'verifySource updates C23 before transfer, shows partial copy on cancel',
    (t) async {
      final h = server.host;
      h.local.unknown = true;
      h.local.verified = 10485760;
      h.local.input = Uint8List(10485760);
      await show(t);
      h.ready = Completer<void>();
      await start(t, 'Загрузить');
      expect(find.text('/home/test.txt'), findsOneWidget);
      await start(t, 'Загрузить на сервер');
      expect(
        t.widget<DeckProgress>(find.byType(DeckProgress)).label,
        contains('0 из 10485760 Б'),
      );
      expect(h.local.events, ['pick', 'verify']);
      await press(t, 'Отменить');
      h.ready!.complete();
      await t.pump();
      expect(find.textContaining('Отменено'), findsOneWidget);
      expect(h.local.events.last, 'cancel');
      expect(server.applied, 0);
    },
  );
  viewTest('too large after verifySource does not reach network', (t) async {
    server.host.local
      ..unknown = true
      ..verified = 67108865;
    await show(t);
    await start(t, 'Загрузить');
    await press(t, 'Загрузить на сервер');
    expect(find.textContaining('64 МиБ'), findsOneWidget);
    expect(server.host.leases, hasLength(1));
  });
  viewTest('Android provider name and possible empty document from preview', (
    t,
  ) async {
    server.files['/home/a'] = Uint8List(1);
    server.host.local
      ..documentName = 'download (2).bin'
      ..finishFailure = 'LOCAL_IO';
    await show(t, android: true);
    t.widget<DeckListItem>(find.byType(DeckListItem)).onTap!();
    await t.pumpAndSettle();
    await start(t, 'Скачать');
    expect(find.textContaining('облачное хранилище'), findsOneWidget);
    expect(find.textContaining('пустой документ'), findsOneWidget);
    expect(server.host.local.events, isEmpty);
    await press(t, 'Выбрать документ');
    expect(find.textContaining('неполный файл'), findsOneWidget);
    expect(find.textContaining('download (2).bin'), findsOneWidget);
  });
  viewTest(
    'explicit decision required for removal, failure and unknown block replay',
    (t) async {
      server.files['/home/a'] = Uint8List(1);
      await show(t);
      choose(t, 'remove');
      await t.pumpAndSettle();
      expect(find.textContaining('Без корзины'), findsOneWidget);
      expect(find.text('/home/a'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DeckPlanSummary),
          matching: find.text('ops@example.com:22'),
        ),
        findsOneWidget,
      );
      await press(t, 'Отменить');
      expect(server.applied, 0);
      server.deny = true;
      choose(t, 'remove');
      await t.pumpAndSettle();
      await press(t, 'Удалить без корзины');
      expect(find.textContaining('Доступ запрещён'), findsOneWidget);
      expect(server.applied, 0);
      server.deny = false;
      server.lose = true;
      choose(t, 'remove');
      await t.pumpAndSettle();
      await press(t, 'Удалить без корзины');
      expect(find.textContaining('Результат неизвестен'), findsOneWidget);
      expect(button(t, 'Создать папку').onPressed, isNull);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
      await press(t, 'Обновить');
      expect(server.applied, 1);
      expect(find.text('Папка пуста'), findsOneWidget);
    },
  );
  viewTest('rename invalid name, refresh failure retains confirmed outcome', (
    t,
  ) async {
    server.files['/home/a'] = Uint8List(1);
    await show(t);
    choose(t, 'rename');
    await t.pumpAndSettle();
    final field = t.widget<DeckTextField>(
      find.byKey(const ValueKey('files-name')),
    );
    field.onChanged!('bad/name');
    await t.pump();
    expect(button(t, 'Переименовать').onPressed, isNull);
    field.onChanged!('other');
    await t.pump();
    expect(find.text('/home/other'), findsOneWidget);
    server.onCall = (op) {
      if (op == 'dir /home') server.deny = true;
    };
    await press(t, 'Переименовать');
    expect(find.textContaining('Изменение подтверждено'), findsOneWidget);
    expect(server.applied, 1);
    expect(server.files.keys, ['/home/other']);
  });

  viewTest(
    'home denied permits an explicit path, with no automatic root request',
    (t) async {
      server.deny = true;
      await show(t);
      expect(find.textContaining('Доступ запрещён'), findsOneWidget);
      expect(server.calls.where((op) => op.startsWith('dir ')), ['dir /home']);
      server.deny = false;
      server.folders.add('/etc');
      server.files['/etc/site'] = Uint8List(3);
      final path = t.widget<DeckTextField>(find.byType(DeckTextField));
      path.onFieldSubmitted!('/etc');
      await t.pumpAndSettle();
      expect(t.widget<DeckPathTree>(find.byType(DeckPathTree)).path, ['/etc']);
      expect(
        t
            .widget<DeckTimestamp>(find.byType(DeckTimestamp))
            .value!
            .millisecondsSinceEpoch,
        10000,
      );
      expect(find.text('site'), findsOneWidget);
    },
  );
  viewTest('old directory and old profile callbacks cannot target a new list', (
    t,
  ) async {
    await show(t);
    final stale = button(t, 'Обновить').onPressed!;
    final input = t
        .widget<DeckTextField>(find.byType(DeckTextField))
        .onFieldSubmitted!;
    await press(t, 'На уровень вверх');
    final old = button(t, 'Создать папку').onPressed!;
    final firstCount = server.calls.length;
    input('/home');
    await stale();
    expect(server.calls.length, firstCount);
    expect(owner.directory!.path, '/');
    owner.leave();
    server.host.profile = testProfile(id: 6);
    server.host.session = fileId(7);
    await owner.enter(server.host.profile);
    final leases = server.host.leases.length;
    await stale();
    old();
    await t.pump();
    expect(server.host.leases.length, leases);
    expect(owner.prompt, isNull);
    expect(owner.activeProfileId, fileId(6));
    expect(owner.directory!.path, '/home');
  });
  viewTest('old confirmation and cancellation cannot control a new action', (
    t,
  ) async {
    await show(t);
    await start(t, 'Загрузить');
    final cancel = button(t, 'Отменить').onPressed!;
    final submit = button(t, 'Загрузить на сервер').onPressed!;
    await press(t, 'Отменить');
    await start(t, 'Загрузить');
    final prompt = owner.prompt;
    await cancel();
    await submit();
    await t.pump();
    expect(owner.prompt, same(prompt));
    expect(server.applied, 0);
    expect(server.host.local.events, ['pick', 'cancel', 'pick']);
    await press(t, 'Отменить');
  });
  viewTest(
    'revocation after rename reports only verified effect while retiring',
    (t) async {
      await show(t);
      final h = server.host;
      h.delayRetire = true;
      h.local.input = Uint8List(17);
      server.beforeList = Completer<void>();
      await start(t, 'Загрузить');
      await start(t, 'Загрузить на сервер');
      expect(server.applied, 1);
      h.session = null;
      h.changed();
      await t.pump();
      expect(owner.result!.redacted, isTrue);
      expect(find.textContaining('Операция подтверждена'), findsOneWidget);
      expect(find.textContaining('не удалось обновить'), findsOneWidget);
      expect(find.textContaining('0 Б'), findsNothing);
      expect(find.textContaining('test.txt'), findsNothing);
      expect(find.byType(DeckProgress), findsNothing);
      h.current.release();
      server.beforeList!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('Операция подтверждена'), findsOneWidget);
      expect(server.applied, 1);
    },
  );
  for (final android in [true, false]) {
    for (final size in [0, 1]) {
      viewTest('destination collision $size bytes Android=$android', (t) async {
        server.files['/home/a'] = Uint8List(size);
        server.host.local
          ..writeFailure = 'CONFLICT'
          ..finishFailure = 'CONFLICT';
        await show(t, android: android);
        choose(t, 'download');
        await t.pumpAndSettle();
        await press(t, 'Выбрать документ');
        expect(
          find.textContaining('неполный файл'),
          android ? findsOneWidget : findsNothing,
        );
        expect(
          find.textContaining('сохранён без изменений'),
          android ? findsNothing : findsOneWidget,
        );
      });
    }
  }
  viewTest('preview never sends secret text to clipboard, history or actions', (
    t,
  ) async {
    const marker = 'private-marker-019';
    final writes = <Object?>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') writes.add(call.arguments);
      return null;
    });
    try {
      server.files['/home/site'] = Uint8List.fromList(marker.codeUnits);
      await show(t);
      t.widget<DeckListItem>(find.byType(DeckListItem)).onTap!();
      await t.pumpAndSettle();
      expect(t.widget<DeckCode>(find.byType(DeckCode)).text, marker);
      expect(owner.result.toString(), isNot(contains(marker)));
      await press(t, 'К списку файлов');
      expect(owner.preview, isNull);
      expect(owner.result, isNull);
      expect(writes, isEmpty);
      expect(server.host.local.events, isEmpty);
      expect(server.applied, 0);
    } finally {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    }
  });
  viewTest(
    'download menu explains absent size without requesting destination',
    (t) async {
      server.attrs['/home/nosize'] = SftpFileAttrs(
        mode: const SftpFileMode.value(0x8180),
      );
      await show(t);
      choose(t, 'download');
      await t.pumpAndSettle();
      expect(
        find.text('Сервер не сообщил размер файла. Скачивание недоступно.'),
        findsOneWidget,
      );
      expect(find.textContaining('другое место'), findsNothing);
      expect(owner.result?.issue, 'UNSUPPORTED');
      expect(server.host.local.events, isEmpty);
      expect(owner.prompt, isNull);
    },
  );
  for (final size in [0, 1]) {
    viewTest('unsupported desktop volume before creation, $size bytes', (
      t,
    ) async {
      server.files['/home/a'] = Uint8List(size);
      server.host.local
        ..writeFailure = 'UNSUPPORTED'
        ..finishFailure = 'UNSUPPORTED';
      await show(t);
      choose(t, 'download');
      await t.pumpAndSettle();
      await press(t, 'Выбрать документ');
      expect(find.textContaining('другую локальную папку'), findsOneWidget);
      expect(find.textContaining('SFTP v3'), findsNothing);
      expect(find.textContaining('неполный файл'), findsNothing);
      expect(owner.result?.partial, isFalse);
      expect(owner.result?.issue, 'UNSUPPORTED');
      expect(server.host.local.out.length, 0);
    });
  }
  for (final issue in ['TIMEOUT', 'INVALID_RESPONSE', 'REVOKED']) {
    viewTest('loss of status after removal, $issue', (t) async {
      server.files['/home/a'] = Uint8List(1);
      final reply = server.ack = Completer<void>();
      await show(t);
      choose(t, 'remove');
      await t.pumpAndSettle();
      await start(t, 'Удалить без корзины');
      expect(server.applied, 1);
      switch (issue) {
        case 'TIMEOUT':
          server.host.clock.advance(const Duration(seconds: 30));
        case 'INVALID_RESPONSE':
          reply.completeError(const FormatException('sensitive raw data'));
        case 'REVOKED':
          server.host.allowed = false;
          server.host.changed();
      }
      await t.pumpAndSettle();
      expect(find.textContaining('Результат неизвестен'), findsOneWidget);
      expect(find.textContaining('sensitive raw data'), findsNothing);
      if (issue == 'REVOKED') {
        expect(owner.result?.redacted, isTrue);
        expect(find.textContaining('Этап'), findsNothing);
        expect(find.textContaining('/home/a'), findsNothing);
      } else {
        expect(
          find.textContaining(
            issue == 'TIMEOUT'
                ? 'время ожидания подтверждения'
                : 'некорректное подтверждение',
          ),
          findsOneWidget,
        );
      }
      if (!reply.isCompleted) reply.complete();
      await t.pump();
      expect(server.applied, 1);
    });
  }
  for (final pendingAck in [true, false]) {
    viewTest(
      'publish phase identifies change without promising rename, pendingAck=$pendingAck',
      (t) async {
        server.files['/home/a'] = Uint8List(0);
        await show(t);
        final delay = Completer<void>();
        if (pendingAck) {
          server.ack = delay;
          choose(t, 'remove');
          await t.pumpAndSettle();
          await start(t, 'Удалить без корзины');
        } else {
          server.sending = delay;
          await start(t, 'Создать папку');
          t
              .widget<DeckTextField>(find.byKey(const ValueKey('files-name')))
              .onChanged!('folder');
          await t.pump();
          await start(t, 'Создать');
        }
        final label = t.widget<DeckProgress>(find.byType(DeckProgress)).label;
        expect(label, contains(pendingAck ? 'Удаление' : 'Создание папки'));
        expect(label, isNot(contains('Переименование')));
        expect(label, contains('Изменение на сервере'));
        await press(t, 'Отменить');
        if (pendingAck) {
          expect(find.textContaining('Результат неизвестен'), findsOneWidget);
          expect(
            find.textContaining('Ожидание отменено после отправки запроса'),
            findsOneWidget,
          );
          expect(
            find.textContaining('Этап «Изменение на сервере»'),
            findsOneWidget,
          );
        } else {
          expect(find.text('Отменено · Изменение на сервере'), findsOneWidget);
        }
        delay.complete();
        await t.pump();
        expect(server.applied, pendingAck ? 1 : 0);
      },
    );
  }
  viewTest('unknown publication is shown while the channel still retires', (
    t,
  ) async {
    await show(t);
    server.lose = true;
    server.host.delayRetire = true;
    await start(t, 'Загрузить');
    await start(t, 'Загрузить на сервер');
    expect(server.applied, 1);
    expect(owner.busy, isTrue);
    expect(find.textContaining('Результат неизвестен'), findsOneWidget);
    expect(find.textContaining('/home/.sd-'), findsOneWidget);
    server.host.clock.advance(const Duration(seconds: 5));
    await t.pump();
    expect(find.textContaining('Канал ещё освобождается'), findsOneWidget);
    expect(button(t, 'Обновить').onPressed, isNull);
    server.host.current.release();
    await t.pumpAndSettle();
    expect(find.textContaining('Результат неизвестен'), findsOneWidget);
    expect(button(t, 'Обновить').onPressed, isNotNull);
    expect(server.applied, 1);
  });
}
