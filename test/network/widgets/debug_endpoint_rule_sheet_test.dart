import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/widgets/debug_endpoint_rule_sheet.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  late List<DebugEndpointRuleDraft?> poppedDrafts;

  setUp(() => poppedDrafts = []);

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                poppedDrafts.add(
                  await showModalBottomSheet<DebugEndpointRuleDraft>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const DebugEndpointRuleSheet(),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> addRule(WidgetTester tester) async {
    await tester.tap(find.text('Add rule'));
    await tester.pumpAndSettle();
  }

  group('DebugEndpointRuleSheet', () {
    testWidgets(
      'should pop a mock rule with the trimmed path, status and body',
      (tester) async {
        // Arrange
        await openSheet(tester);
        await tester.enterText(field('Path contains'), '  /v1/profile  ');
        await tester.enterText(field('Status'), ' 404 ');
        await tester.enterText(
          field('Body (JSON or text)'),
          '{"error": "gone"}',
        );

        // Act
        await addRule(tester);

        // Assert
        expect(poppedDrafts.single, (
          pathContains: '/v1/profile',
          fault: DebugNetworkFault.mockResponse,
          mockStatusCode: 404,
          mockBody: '{"error": "gone"}',
        ));
      },
    );

    testWidgets('should refuse an empty path', (tester) async {
      // Arrange
      await openSheet(tester);
      await tester.enterText(field('Path contains'), '   ');

      // Act
      await addRule(tester);

      // Assert
      expect(find.text('Enter part of the path'), findsOneWidget);
      expect(poppedDrafts, isEmpty);
    });

    for (final status in ['99', '600', 'abc', '']) {
      testWidgets('should refuse the mock status "$status"', (tester) async {
        // Arrange
        await openSheet(tester);
        await tester.enterText(field('Path contains'), '/v1/profile');
        await tester.enterText(field('Status'), status);

        // Act
        await addRule(tester);

        // Assert
        expect(find.text('Enter a status from 100 to 599'), findsOneWidget);
        expect(poppedDrafts, isEmpty);
      });
    }

    for (final status in [100, 599]) {
      testWidgets('should accept the edge status $status', (tester) async {
        // Arrange
        await openSheet(tester);
        await tester.enterText(field('Path contains'), '/v1/profile');
        await tester.enterText(field('Status'), '$status');

        // Act
        await addRule(tester);

        // Assert
        expect(poppedDrafts.single?.mockStatusCode, status);
      });
    }

    testWidgets('should hide the mock fields for another fault', (
      tester,
    ) async {
      // Arrange
      await openSheet(tester);

      // Act
      await tester.tap(find.text(DebugNetworkFault.offline.label));
      await tester.pumpAndSettle();

      // Assert
      expect(field('Status'), findsNothing);
      expect(field('Body (JSON or text)'), findsNothing);
    });

    testWidgets(
      'should ignore a bad mock status once another fault is picked',
      (tester) async {
        // Arrange
        await openSheet(tester);
        await tester.enterText(field('Path contains'), '/v1/cards');
        await tester.enterText(field('Status'), 'abc');
        await tester.tap(find.text(DebugNetworkFault.timeout.label));
        await tester.pumpAndSettle();

        // Act
        await addRule(tester);

        // Assert
        expect(poppedDrafts.single, (
          pathContains: '/v1/cards',
          fault: DebugNetworkFault.timeout,
          mockStatusCode: 200,
          mockBody: '',
        ));
      },
    );

    testWidgets('should offer only the faults a rule can use', (tester) async {
      // Arrange

      // Act
      await openSheet(tester);

      // Assert
      for (final fault in DebugEndpointRuleSheet.ruleFaults) {
        expect(find.text(fault.label), findsOneWidget);
      }
      expect(find.text(DebugNetworkFault.none.label), findsNothing);
    });

    testWidgets('should pop null when dismissed', (tester) async {
      // Arrange
      await openSheet(tester);

      // Act
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Assert
      expect(poppedDrafts, [null]);
    });
  });
}
