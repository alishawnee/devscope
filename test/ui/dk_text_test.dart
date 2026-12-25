import 'package:devscope/src/ui/dk_text.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  Future<Text> pumpText(WidgetTester tester, DkText text) async {
    await tester.pumpWidget(TestApp(home: Scaffold(body: text)));
    return tester.widget<Text>(find.text(text.text));
  }

  group('DkText picks its color', () {
    testWidgets("should use the style's default color", (tester) async {
      // Arrange

      // Act
      final body = await pumpText(tester, const DkText('body'));
      final caption = await pumpText(
        tester,
        const DkText('caption', style: DkTextStyle.caption),
      );

      // Assert
      expect(body.style!.color, DkColors.white);
      expect(caption.style!.color, DkColors.gray300);
      expect(caption.style!.fontSize, 12);
    });

    testWidgets('should use a given color over the default', (tester) async {
      // Arrange

      // Act
      final text = await pumpText(
        tester,
        const DkText(
          'oops',
          style: DkTextStyle.caption,
          color: DkTextColor.error,
        ),
      );

      // Assert
      expect(text.style!.color, DkColors.error);
    });

    testWidgets('should let a custom color win over a given color', (
      tester,
    ) async {
      // Arrange

      // Act
      final text = await pumpText(
        tester,
        const DkText(
          'custom',
          color: DkTextColor.warning,
          customColor: DkColors.toolPink,
        ),
      );

      // Assert
      expect(text.style!.color, DkColors.toolPink);
    });

    testWidgets('should pass its line limit, overflow and alignment', (
      tester,
    ) async {
      // Arrange

      // Act
      final text = await pumpText(
        tester,
        const DkText(
          'long',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
        ),
      );

      // Assert
      expect(text.maxLines, 2);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(text.textAlign, TextAlign.end);
    });
  });

  group('DkTextStyle', () {
    test('should draw code in a monospaced font', () {
      // Arrange

      // Act
      final style = DkTextStyle.code.textStyle;

      // Assert
      expect(style.fontFamily, 'monospace');
      expect(DkTextStyle.code.defaultColor, DkTextColor.primary);
    });

    test('should give labels and captions the secondary color', () {
      // Arrange

      // Act
      final secondary = [
        for (final style in DkTextStyle.values)
          if (style.defaultColor == DkTextColor.secondary) style,
      ];

      // Assert
      expect(secondary, [DkTextStyle.caption, DkTextStyle.label]);
    });
  });
}
