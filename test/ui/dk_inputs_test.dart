import 'package:devscope/src/ui/dk_inputs.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child) =>
      tester.pumpWidget(TestApp(home: Scaffold(body: child)));

  InputDecoration decorationOf(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).decoration!;

  group('DkTextField', () {
    testWidgets('should show its label, placeholder and error', (tester) async {
      // Arrange

      // Act
      await pump(
        tester,
        const DkTextField(
          label: 'Base URL',
          placeholder: 'https://',
          errorText: 'Not a URL',
          prefixIcon: Icons.link,
        ),
      );

      // Assert
      expect(find.text('Base URL'), findsOneWidget);
      expect(find.text('https://'), findsOneWidget);
      expect(find.text('Not a URL'), findsOneWidget);
      expect(find.byIcon(Icons.link), findsOneWidget);
    });

    testWidgets('should report typed text to its controller and callback', (
      tester,
    ) async {
      // Arrange
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final changes = <String>[];
      await pump(
        tester,
        DkTextField(controller: controller, onChanged: changes.add),
      );

      // Act
      await tester.enterText(find.byType(TextField), 'staging');

      // Assert
      expect(controller.text, 'staging');
      expect(changes, ['staging']);
    });

    testWidgets('should fill only when given a fill color', (tester) async {
      // Arrange
      await pump(tester, const DkTextField());
      final unfilled = decorationOf(tester);

      // Act
      await pump(tester, const DkTextField(fillColor: DkColors.gray950));
      final filled = decorationOf(tester);

      // Assert
      expect(unfilled.filled, isFalse);
      expect(unfilled.prefixIcon, isNull);
      expect(filled.filled, isTrue);
      expect(filled.fillColor, DkColors.gray950);
    });
  });

  group('DkChip', () {
    testWidgets('should report a tap', (tester) async {
      // Arrange
      var tapCount = 0;
      await pump(tester, DkChip(label: 'prod', onTap: () => tapCount++));

      // Act
      await tester.tap(find.text('prod'));

      // Assert
      expect(tapCount, 1);
    });

    testWidgets('should be disabled without a tap callback', (tester) async {
      // Arrange

      // Act
      await pump(tester, const DkChip(label: 'prod'));

      // Assert
      expect(
        tester.widget<ChoiceChip>(find.byType(ChoiceChip)).onSelected,
        isNull,
      );
    });

    testWidgets('should be compact when small', (tester) async {
      // Arrange

      // Act
      await pump(tester, const DkChip(label: 'prod', size: DkChipSize.small));

      // Assert
      final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip));
      expect(chip.visualDensity, VisualDensity.compact);
      expect(chip.labelStyle!.color, DkColors.gray100);
    });
  });
}
