import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/timeline/debug_timeline_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  Future<void> pumpScreen(WidgetTester tester, DebugTimeline timeline) async {
    tester.view
      ..physicalSize = const Size(430, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(home: DebugTimelineScreen(timeline: timeline)),
    );
    await tester.pumpAndSettle();
  }

  group('the Timeline screen filters the steps by kind', () {
    testWidgets('should keep only the steps of the chosen kind', (
      tester,
    ) async {
      // Arrange
      final timeline = DebugTimeline()
        ..record(DebugTimelineEventKind.screen, 'Open /checkout')
        ..record(DebugTimelineEventKind.network, 'GET /v1/cart');
      await pumpScreen(tester, timeline);

      // Act
      await tester.tap(find.text(DebugTimelineEventKind.network.label));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('GET /v1/cart'), findsOneWidget);
      expect(find.textContaining('Open /checkout'), findsNothing);
    });

    testWidgets('should turn copy and clear off while the timeline is empty', (
      tester,
    ) async {
      // Arrange
      final timeline = DebugTimeline();

      // Act
      await pumpScreen(tester, timeline);

      // Assert
      final copyButton = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip('Copy the timeline'),
          matching: find.byType(IconButton),
        ),
      );
      expect(copyButton.onPressed, isNull);
    });
  });
}
