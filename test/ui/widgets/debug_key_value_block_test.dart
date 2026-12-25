import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpBlock(WidgetTester tester, Map<String, String> entries) =>
      tester.pumpWidget(
        TestApp(
          home: Scaffold(body: DebugKeyValueBlock(entries: entries)),
        ),
      );

  group('DebugKeyValueBlock', () {
    testWidgets('should show "(none)" when empty', (tester) async {
      // Arrange

      // Act
      await pumpBlock(tester, const {});

      // Assert
      expect(find.text('(none)'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
    });

    testWidgets('should show one key: value line per entry, in order', (
      tester,
    ) async {
      // Arrange
      const entries = {
        'Content-Type': 'application/json',
        'Authorization': '***',
      };

      // Act
      await pumpBlock(tester, entries);

      // Assert
      final lines = [
        for (final text in tester.widgetList<SelectableText>(
          find.byType(SelectableText),
        ))
          text.textSpan!.toPlainText(),
      ];
      expect(lines, ['Content-Type: application/json', 'Authorization: ***']);
      expect(find.text('(none)'), findsNothing);
    });

    testWidgets('should show an empty value after its key', (tester) async {
      // Arrange

      // Act
      await pumpBlock(tester, const {'X-Empty': ''});

      // Assert
      final text = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(text.textSpan!.toPlainText(), 'X-Empty: ');
    });
  });
}
