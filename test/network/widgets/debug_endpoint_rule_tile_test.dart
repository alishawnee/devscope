import 'package:devscope/src/network/chaos/debug_endpoint_rule.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/widgets/debug_endpoint_rule_tile.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpTile(
    WidgetTester tester,
    DebugEndpointRule rule, {
    VoidCallback? onRemove,
  }) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: DebugEndpointRuleTile(rule: rule, onRemove: onRemove ?? () {}),
        ),
      ),
    );
  }

  group('DebugEndpointRuleTile', () {
    testWidgets('should show a mock rule path and status', (tester) async {
      // Arrange
      const rule = DebugEndpointRule(
        id: 1,
        pathContains: '/v1/profile',
        fault: DebugNetworkFault.mockResponse,
        mockStatusCode: 404,
      );

      // Act
      await pumpTile(tester, rule);

      // Assert
      expect(find.text('Path contains /v1/profile'), findsOneWidget);
      expect(find.text('Mock 404'), findsOneWidget);
    });

    testWidgets('should say an exact path rule matches only that path', (
      tester,
    ) async {
      // Arrange
      const rule = DebugEndpointRule(
        id: 1,
        pathContains: '/v1/cards',
        fault: DebugNetworkFault.timeout,
        isExactPath: true,
      );

      // Act
      await pumpTile(tester, rule);

      // Assert
      expect(find.text('Path is /v1/cards'), findsOneWidget);
      expect(find.text('Timeout'), findsOneWidget);
    });

    testWidgets('should report a tap on remove', (tester) async {
      // Arrange
      var removeCount = 0;
      await pumpTile(
        tester,
        const DebugEndpointRule(
          id: 1,
          pathContains: '/v1/cards',
          fault: DebugNetworkFault.offline,
        ),
        onRemove: () => removeCount++,
      );

      // Act
      await tester.tap(find.byTooltip('Remove rule'));

      // Assert
      expect(removeCount, 1);
    });
  });
}
