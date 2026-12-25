import 'package:devscope/src/ui/widgets/debug_json_tree.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('tryDecode reads JSON bodies', () {
    test('should decode a JSON object given as text', () {
      // Arrange

      // Act
      final decoded = DebugJsonTree.tryDecode('{"name": "Dev"}');

      // Assert
      expect(decoded, {'name': 'Dev'});
    });

    test('should give null for plain text', () {
      // Arrange

      // Act
      final decoded = DebugJsonTree.tryDecode('not json');

      // Assert
      expect(decoded, isNull);
    });
  });

  group('the JSON tree opens and closes branches', () {
    final profile = {
      'businesses': [
        {'name': 'Dev Restaurant', 'accounts': 2},
      ],
      'isActive': true,
    };

    testWidgets('should show the first level and close deeper branches', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DebugJsonTree(data: profile)),
        ),
      );

      // Assert
      expect(find.textContaining('businesses'), findsOneWidget);
      expect(find.textContaining('Dev Restaurant'), findsNothing);
    });

    testWidgets('should open a branch when its key is tapped', (tester) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DebugJsonTree(data: profile, initiallyExpandedDepth: 2),
          ),
        ),
      );

      // Act
      await tester.tap(find.textContaining('[0]'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('Dev Restaurant'), findsOneWidget);
    });
  });

  group('the JSON tree shows a big list a page at a time', () {
    testWidgets('should draw the first hundred items of a long list', (
      tester,
    ) async {
      // Arrange
      final transactions = [for (var index = 0; index < 5000; index++) index];

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DebugJsonTree(data: transactions),
            ),
          ),
        ),
      );

      // Assert
      expect(find.byType(DebugJsonNode), findsNWidgets(101));
      expect(find.text('Show 100 more (4900 left)'), findsOneWidget);
    });

    testWidgets('should draw the next page when asked', (tester) async {
      // Arrange
      final transactions = [for (var index = 0; index < 150; index++) index];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DebugJsonTree(data: transactions),
            ),
          ),
        ),
      );

      // Act
      await tester.ensureVisible(find.text('Show 50 more (50 left)'));
      await tester.tap(find.text('Show 50 more (50 left)'));
      await tester.pump();

      // Assert
      expect(find.byType(DebugJsonNode), findsNWidgets(151));
      expect(find.textContaining('more ('), findsNothing);
    });
  });
}
