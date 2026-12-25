import 'package:devscope/src/ui/widgets/debug_payload_editor.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  group('DebugPayloadEditor', () {
    testWidgets('should edit the body in its controller', (tester) async {
      // Arrange
      final controller = TextEditingController(text: '{"a": 1}');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        TestApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DebugPayloadEditor(controller: controller),
            ),
          ),
        ),
      );

      // Act
      final shownFirst = find.text('{"a": 1}').evaluate().length;
      await tester.enterText(find.byType(TextField), '{\n  "a": 2\n}');

      // Assert
      expect(find.text('Payload (editable JSON)'), findsOneWidget);
      expect(shownFirst, 1);
      expect(controller.text, '{\n  "a": 2\n}');
    });

    testWidgets('should take several lines of JSON', (tester) async {
      // Arrange
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      // Act
      await tester.pumpWidget(
        TestApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DebugPayloadEditor(controller: controller),
            ),
          ),
        ),
      );

      // Assert
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.minLines, 6);
      expect(field.maxLines, 12);
      expect(field.keyboardType, TextInputType.multiline);
      expect(field.textInputAction, TextInputAction.newline);
      expect(field.decoration!.hintText, '{\n  "key": "value"\n}');
    });
  });
}
