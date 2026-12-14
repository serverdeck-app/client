import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serverdeck/domain/error_presentation.dart';
import 'package:serverdeck/domain/models.dart';
import 'package:serverdeck/domain/actor.dart';
import 'package:serverdeck/domain/app_operations.dart';
import 'package:serverdeck/profiles/profile_controller.dart';
import 'package:serverdeck/profiles/profile_form.dart';
import 'package:serverdeck/runtime/android_platform.dart';
import 'package:serverdeck/theme/brand_theme.dart';

final class PickerOperations extends Fake implements AppOperations {
  int calls = 0;
  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    return super.noSuchMethod(invocation);
  }
}

void main() {
  for (final mobile in [true, false]) {
    for (final code in [
      'INVALID_ARGUMENT',
      mobile ? 'KEY_PICK_UNAVAILABLE' : 'STORAGE_IO',
    ]) {
      testWidgets(
        'key picker mobile=$mobile $code keeps its category and never displays native details',
        (tester) async {
          final operations = PickerOperations(),
              expected = code == 'INVALID_ARGUMENT'
                  ? FailureCode.invalidArgument
                  : FailureCode.storageUnavailable;
          final c = ProfileController(
            operations: operations,
            actor: ActorAuthority('00000001-0000-4000-8000-000000000000').ui,
            newId: () => '00000002-0000-4000-8000-000000000000',
            poll: false,
          );
          addTearDown(c.dispose);
          await tester.pumpWidget(
            MaterialApp(
              theme: BrandTheme.dark,
              home: ProfileForm(
                controller: c,
                confirmDiscard: mobile ? () async => true : null,
                pickKey: () async {
                  if (mobile) throw AndroidPlatformFailure(code);
                  throw PlatformException(
                    code: code,
                    message: 'synthetic-sensitive-native-detail',
                    details: 'synthetic-secret',
                  );
                },
              ),
            ),
          );
          await tester.tap(find.byType(DropdownButtonFormField<AuthKind>));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Приватный ключ SSH').last);
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Выбрать файл ключа'));
          await tester.tap(find.text('Выбрать файл ключа'));
          await tester.pumpAndSettle();
          final presentation = OperationPresentation.of(
            OperationFailure(expected, field: OperationField.authentication),
          );
          if (mobile) {
            expect(
              find.text(
                code == 'INVALID_ARGUMENT'
                    ? 'Выберите файл ключа размером до 1 МиБ включительно'
                    : 'Не удалось прочитать файл ключа',
              ),
              findsOneWidget,
            );
          } else {
            expect(find.text(presentation.message), findsOneWidget);
            expect(find.text(presentation.nextStep), findsOneWidget);
          }
          expect(
            find.textContaining('synthetic-sensitive-native-detail'),
            findsNothing,
          );
          expect(find.textContaining('synthetic-secret'), findsNothing);
          expect(operations.calls, 0);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
