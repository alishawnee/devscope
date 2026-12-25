// material.dart is deprecated from Flutter 3.47; the floor is 3.44.
import 'package:devscope/devscope.dart';
import 'package:devscope_example/main.dart' as example;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DevScope.reset);

  group('the example app', () {
    testWidgets('should start and open the debug panel from its bug button', (
      tester,
    ) async {
      // Arrange
      example.main();
      await tester.pumpAndSettle();
      expect(find.text('devscope example'), findsOneWidget);

      // Act
      await tester.tap(find.byIcon(Icons.bug_report_rounded));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsOneWidget);
      expect(find.byIcon(Icons.bug_report_rounded), findsNothing);
    });
  });
}
