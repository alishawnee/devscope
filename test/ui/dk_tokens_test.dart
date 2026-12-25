import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DkInsets', () {
    test('should build insets from a spacing value', () {
      // Arrange
      const value = DkSpacing.space2;

      // Act
      final all = value.allInsets;
      final horizontal = value.horizontalInsets;
      final vertical = 3.verticalInsets;

      // Assert
      expect(all, const EdgeInsets.all(8));
      expect(horizontal, const EdgeInsets.symmetric(horizontal: 8));
      expect(vertical, const EdgeInsets.symmetric(vertical: 3));
    });
  });

  test('DkTypography.code should fall back to a monospaced iOS font', () {
    expect(DkTypography.code.fontFamily, 'monospace');
    expect(DkTypography.code.fontFamilyFallback, contains('Menlo'));
  });

  group('DkSpacing', () {
    test('should space on the 4 px grid', () {
      // Arrange

      // Act
      final vertical = DkSpacing.verticalSpaceMd as SizedBox;
      final horizontal = DkSpacing.horizontalSpaceSm as SizedBox;

      // Assert
      expect(vertical.height, DkSpacing.space4);
      expect(vertical.width, isNull);
      expect(horizontal.width, DkSpacing.space2);
      expect(horizontal.height, isNull);
    });
  });

  group('DkColors.onColor', () {
    test('should pick dark text on light colors and white on dark ones', () {
      // Arrange

      // Act
      final onWhite = DkColors.onColor(DkColors.white);
      final onAccent = DkColors.onColor(DkColors.accent);
      final onBlack = DkColors.onColor(DkColors.black);
      final onError = DkColors.onColor(DkColors.error);

      // Assert
      expect(onWhite, DkColors.gray900);
      expect(onAccent, DkColors.gray900);
      expect(onBlack, DkColors.white);
      expect(onError, DkColors.white);
    });
  });

  group('DkBorder', () {
    testWidgets('should draw the border over the widget', (tester) async {
      // Arrange
      const child = SizedBox(width: 10, height: 10);

      // Act
      await tester.pumpWidget(
        child.withBorder(color: DkColors.error, radius: DkRadius.md),
      );

      // Assert
      final box = tester.widget<DecoratedBox>(find.byType(DecoratedBox));
      final decoration = box.decoration as BoxDecoration;
      expect(box.position, DecorationPosition.foreground);
      expect(decoration.border, Border.all(color: DkColors.error));
      expect(decoration.borderRadius, DkRadius.md);
    });
  });

  group('DkTheme.panel', () {
    test('should be dark on a black background', () {
      // Arrange

      // Act
      final theme = DkTheme.panel();

      // Assert
      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, DkColors.black);
      expect(theme.appBarTheme.backgroundColor, DkColors.black);
      expect(theme.appBarTheme.foregroundColor, DkColors.white);
    });
  });
}
