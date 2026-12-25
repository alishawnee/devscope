import 'package:devscope/src/ui/dk_buttons.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  Future<void> pumpButton(WidgetTester tester, Widget button) =>
      tester.pumpWidget(
        TestApp(
          home: Scaffold(body: Center(child: button)),
        ),
      );

  ButtonStyle styleOf(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).style!;

  group('DkButton', () {
    testWidgets('should report a tap', (tester) async {
      // Arrange
      var tapCount = 0;
      await pumpButton(
        tester,
        DkButton.primary(text: 'Send', onPressed: () => tapCount++),
      );

      // Act
      await tester.tap(find.text('Send'));

      // Assert
      expect(tapCount, 1);
    });

    testWidgets('should spin and ignore taps while loading', (tester) async {
      // Arrange
      var tapCount = 0;
      await pumpButton(
        tester,
        DkButton.primary(
          text: 'Send',
          isLoading: true,
          onPressed: () => tapCount++,
        ),
      );

      // Act
      await tester.tap(find.byType(FilledButton));

      // Assert
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Send'), findsNothing);
      expect(tapCount, 0);
    });

    testWidgets('should show its icon before the text', (tester) async {
      // Arrange

      // Act
      await pumpButton(
        tester,
        DkButton.secondary(text: 'Copy', icon: Icons.copy, onPressed: () {}),
      );

      // Assert
      expect(find.byIcon(Icons.copy), findsOneWidget);
      expect(
        tester.getTopLeft(find.byIcon(Icons.copy)).dx,
        lessThan(tester.getTopLeft(find.text('Copy')).dx),
      );
    });

    testWidgets('should color each kind and pick a readable text color', (
      tester,
    ) async {
      // Arrange
      const kinds = {
        'primary': (DkColors.accent, DkColors.gray900),
        'secondary': (DkColors.gray800, DkColors.white),
        'danger': (DkColors.error, DkColors.white),
      };

      for (final MapEntry(key: kind, value: (background, foreground))
          in kinds.entries) {
        // Act
        await pumpButton(tester, switch (kind) {
          'primary' => DkButton.primary(text: kind, onPressed: () {}),
          'secondary' => DkButton.secondary(text: kind, onPressed: () {}),
          _ => DkButton.danger(text: kind, onPressed: () {}),
        });

        // Assert
        final style = styleOf(tester);
        expect(style.backgroundColor!.resolve({}), background, reason: kind);
        expect(style.foregroundColor!.resolve({}), foreground, reason: kind);
      }
    });

    testWidgets('should be as tall as its size', (tester) async {
      // Arrange
      const heights = {
        DkButtonSize.small: 36.0,
        DkButtonSize.medium: 44.0,
        DkButtonSize.large: 52.0,
      };

      for (final MapEntry(key: size, value: height) in heights.entries) {
        // Act
        await pumpButton(
          tester,
          DkButton.primary(text: 'Go', size: size, onPressed: () {}),
        );

        // Assert
        expect(
          styleOf(tester).minimumSize!.resolve({}),
          Size(0, height),
          reason: '$size',
        );
      }
    });

    testWidgets('should fill the width only when full width', (tester) async {
      // Arrange
      await pumpButton(
        tester,
        DkButton.primary(text: 'Go', isFullWidth: true, onPressed: () {}),
      );
      final screenWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;

      // Act
      final fullWidth = tester.getSize(find.byType(FilledButton)).width;
      await pumpButton(tester, DkButton.primary(text: 'Go', onPressed: () {}));
      final fittedWidth = tester.getSize(find.byType(FilledButton)).width;

      // Assert
      expect(fullWidth, screenWidth);
      expect(fittedWidth, lessThan(screenWidth));
    });

    testWidgets('should cut a long text instead of overflowing', (
      tester,
    ) async {
      // Arrange

      // Act
      await pumpButton(
        tester,
        SizedBox(
          width: 120,
          child: DkButton.primary(
            text: 'A very long label that cannot fit in the button',
            icon: Icons.send,
            onPressed: () {},
          ),
        ),
      );

      // Assert
      expect(tester.takeException(), isNull);
      final text = tester.widget<Text>(find.textContaining('A very long'));
      expect(text.overflow, TextOverflow.ellipsis);
    });
  });

  group('DkIconButton', () {
    testWidgets('should report a tap and show its tooltip', (tester) async {
      // Arrange
      var tapCount = 0;
      await pumpButton(
        tester,
        DkIconButton.sm(
          icon: Icons.delete,
          tooltip: 'Clear',
          iconColor: DkColors.error,
          onPressed: () => tapCount++,
        ),
      );

      // Act
      await tester.tap(find.byIcon(Icons.delete));

      // Assert
      expect(tapCount, 1);
      expect(find.byTooltip('Clear'), findsOneWidget);
      final button = tester.widget<IconButton>(find.byType(IconButton));
      expect(button.color, DkColors.error);
      expect(tester.widget<Icon>(find.byIcon(Icons.delete)).size, 20);
    });

    testWidgets('should be disabled without a callback', (tester) async {
      // Arrange

      // Act
      await pumpButton(
        tester,
        const DkIconButton.sm(icon: Icons.delete, onPressed: null),
      );

      // Assert
      expect(
        tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNull,
      );
    });
  });
}
