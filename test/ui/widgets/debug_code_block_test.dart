import 'package:devscope/src/ui/dk_tokens.dart';
import 'package:devscope/src/ui/widgets/debug_code_block.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<SelectableText> pumpBlock(
    WidgetTester tester,
    DebugCodeBlock block,
  ) async {
    await tester.pumpWidget(TestApp(home: Scaffold(body: block)));
    return tester.widget<SelectableText>(find.byType(SelectableText));
  }

  group('DebugCodeBlock', () {
    testWidgets('should show its content as selectable monospaced text', (
      tester,
    ) async {
      // Arrange
      const trace = '#0 main (file.dart:1)\n#1 run (file.dart:2)';

      // Act
      final text = await pumpBlock(
        tester,
        const DebugCodeBlock(content: trace),
      );

      // Assert
      expect(text.data, trace);
      expect(text.style!.fontFamily, 'monospace');
      expect(text.style!.color, DkColors.gray100);
    });

    testWidgets('should use the given text color', (tester) async {
      // Arrange

      // Act
      final text = await pumpBlock(
        tester,
        const DebugCodeBlock(content: 'boom', textColor: DkColors.error),
      );

      // Assert
      expect(text.style!.color, DkColors.error);
    });
  });
}
