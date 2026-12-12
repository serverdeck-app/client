import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/ui/deck_terminal.dart';
import 'package:xterm/core.dart';

import '../support/component_cases.dart';

void main() {
  testWidgets('editable paste is delegated before any terminal input', (
    tester,
  ) async {
    final terminal = Terminal();
    final output = <String>[], pasted = <String>[];
    terminal.onOutput = output.add;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData')
          return {'text': 'first\nsecond'};
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      componentHarness(
        SizedBox(
          height: 240,
          child: DeckTerminal(
            terminal: terminal,
            readOnly: false,
            onPaste: (text) async {
              pasted.add(text);
            },
            onResize: (_, __) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byType(DeckTerminal));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(pasted, ['first\nsecond']);
    expect(output, isEmpty);
    Actions.invoke(
      FocusManager.instance.primaryFocus!.context!,
      const PasteTextIntent(SelectionChangedCause.keyboard),
    );
    await tester.pump();
    expect(pasted, ['first\nsecond', 'first\nsecond']);
    expect(output, isEmpty);
  });
  testWidgets(
    'platform multiline edits delegate while ordinary text and Enter remain input',
    (tester) async {
      final terminal = Terminal();
      final output = <String>[], pasted = <String>[];
      terminal.onOutput = output.add;
      await tester.pumpWidget(
        componentHarness(
          SizedBox(
            height: 240,
            child: DeckTerminal(
              terminal: terminal,
              readOnly: false,
              onPaste: (text) async {
                pasted.add(text);
              },
              onResize: (_, __) {},
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DeckTerminal));
      await tester.pump();
      for (final text in ['first\nsecond', '\n', '\r\n']) {
        tester.testTextInput.enterText(text);
        await tester.pump();
      }
      expect(pasted, ['first\nsecond', '\n', '\r\n']);
      expect(output, isEmpty);
      tester.testTextInput.enterText('plain');
      await tester.pump();
      expect(output.join(), 'plain');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(output.join(), 'plain\r');
      expect(pasted.length, 3);
    },
  );
  testWidgets(
    'Windows text input attaches to the view and discards abandoned composition',
    (tester) async {
      final terminal = Terminal();
      final readOnly = ValueNotifier(false);
      addTearDown(readOnly.dispose);
      final output = <String>[];
      terminal.onOutput = output.add;
      await tester.pumpWidget(
        componentHarness(
          SizedBox(
            height: 240,
            child: ValueListenableBuilder<bool>(
              valueListenable: readOnly,
              builder: (_, locked, __) => DeckTerminal(
                terminal: terminal,
                readOnly: locked,
                onPaste: (_) async {},
                onResize: (_, __) {},
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DeckTerminal));
      await tester.pump();

      expect(tester.testTextInput.setClientArgs?['viewId'], tester.view.viewId);
      expect(tester.testTextInput.setClientArgs?['enableDeltaModel'], isTrue);
      Future<void> sendWindowsDelta(
        String oldText, {
        String? inserted,
        TextRange? replaced,
        TextRange composing = TextRange.empty,
        int? caretOffset,
      }) async {
        final setClient = tester.testTextInput.log.lastWhere(
          (call) => call.method == 'TextInput.setClient',
        );
        final clientId = (setClient.arguments as List<dynamic>).first;
        final range = replaced ?? TextRange.collapsed(oldText.length);
        final text = inserted == null
            ? oldText
            : oldText.replaceRange(range.start, range.end, inserted);
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          SystemChannels.textInput.name,
          const JSONMethodCodec().encodeMethodCall(
            MethodCall('TextInputClient.updateEditingStateWithDeltas', [
              clientId,
              {
                'deltas': [
                  {
                    ...TextEditingValue(
                      text: text,
                      selection: TextSelection.collapsed(
                        offset: caretOffset ?? text.length,
                      ),
                      composing: composing,
                    ).toJSON(),
                    'oldText': oldText,
                    'deltaText': inserted ?? '',
                    'deltaStart': inserted == null ? -1 : range.start,
                    'deltaEnd': inserted == null ? -1 : range.end,
                  },
                ],
              },
            ]),
          ),
          (_) {},
        );
      }

      const firstCharacter = TextRange(start: 0, end: 1);
      const secondCharacter = TextRange(start: 1, end: 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit6, character: '^');
      await sendWindowsDelta('', composing: const TextRange.collapsed(0));
      await sendWindowsDelta('', inserted: 'e', composing: firstCharacter);
      await sendWindowsDelta(
        'e',
        inserted: 'ê',
        replaced: firstCharacter,
        composing: firstCharacter,
      );
      expect(output, isEmpty);
      await sendWindowsDelta('ê');
      await sendWindowsDelta('', inserted: 'а');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(output, ['ê', 'а', '\r']);

      await sendWindowsDelta('', composing: const TextRange.collapsed(0));
      await sendWindowsDelta('', inserted: '確', composing: firstCharacter);
      await sendWindowsDelta('確', inserted: 'に', composing: secondCharacter);
      expect(output, ['ê', 'а', '\r', '確']);
      final configurationUpdates = tester.testTextInput.log.where(
        (call) => call.method == 'TextInput.setEditingState',
      );
      final resets = configurationUpdates.length;
      await sendWindowsDelta(
        '確に',
        inserted: '',
        replaced: secondCharacter,
        composing: const TextRange.collapsed(1),
      );
      expect(configurationUpdates.length, resets);
      await sendWindowsDelta('確', inserted: '認', composing: secondCharacter);
      await sendWindowsDelta('確認');
      expect(output, ['ê', 'а', '\r', '確', '認']);

      await sendWindowsDelta('', composing: const TextRange.collapsed(0));
      await sendWindowsDelta('', inserted: '定', composing: firstCharacter);
      await sendWindowsDelta('定', inserted: 'n', composing: secondCharacter);
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pump();
      expect(tester.testTextInput.hasAnyClients, isFalse);
      await tester.tap(find.byType(DeckTerminal));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(output, ['ê', 'а', '\r', '確', '認', '定', '\r']);

      output.clear();
      await sendWindowsDelta('', inserted: 'a');
      await sendWindowsDelta('a', inserted: 'b');
      await sendWindowsDelta('', inserted: 'a');
      expect(output, ['a', 'b', 'a']);

      output.clear();
      const twoCharacters = TextRange(start: 0, end: 2);
      await sendWindowsDelta('', composing: const TextRange.collapsed(0));
      await sendWindowsDelta('', inserted: '候補', composing: twoCharacters);
      await sendWindowsDelta(
        '候補',
        inserted: 'x',
        composing: firstCharacter,
        caretOffset: 1,
      );
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.textInput.name,
        const JSONMethodCodec().encodeMethodCall(
          const MethodCall('TextInputClient.requestExistingInputState'),
        ),
        (_) {},
      );
      expect(tester.testTextInput.editingState?['text'], 'x');
      expect(output, isEmpty);
      await sendWindowsDelta('x');
      expect(output, ['x']);

      await sendWindowsDelta('', composing: const TextRange.collapsed(0));
      await sendWindowsDelta('', inserted: 'n', composing: firstCharacter);
      readOnly.value = true;
      await tester.pump();
      await tester.tap(find.byType(DeckTerminal));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(output, ['x']);
    },
    variant: TargetPlatformVariant({TargetPlatform.windows}),
  );
  testWidgets(
    'terminal renders one supplied model and forwards keyboard input',
    (tester) async {
      final terminal = Terminal();
      final output = <String>[];
      terminal.onOutput = output.add;
      terminal.write('synthetic');
      await tester.pumpWidget(
        componentHarness(
          SizedBox(
            height: 240,
            child: DeckTerminal(
              terminal: terminal,
              readOnly: false,
              onPaste: (_) async {},
              onResize: (_, __) {},
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DeckTerminal));
      await tester.pump();
      tester.testTextInput.enterText('a');
      await tester.pump();
      expect(output.join(), contains('a'));
      expect(terminal.buffer.lines[0].getText(), contains('synthetic'));
    },
  );
  testWidgets(
    'read only terminal sends no keys and paste uses explicit callback',
    (tester) async {
      final terminal = Terminal();
      final output = <String>[], pasted = <String>[];
      terminal.onOutput = output.add;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.getData')
            return {'text': 'first\nsecond'};
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        componentHarness(
          SizedBox(
            height: 240,
            child: DeckTerminal(
              terminal: terminal,
              readOnly: true,
              onPaste: (text) async {
                pasted.add(text);
              },
              onResize: (_, __) {},
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DeckTerminal));
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      expect(output, isEmpty);
      expect(pasted, isEmpty);
    },
  );
}
