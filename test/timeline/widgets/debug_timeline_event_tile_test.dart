import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/timeline/widgets/debug_timeline_event_tile.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpTile(WidgetTester tester, DebugTimelineEvent event) =>
      tester.pumpWidget(
        TestApp(
          home: Scaffold(body: DebugTimelineEventTile(event: event)),
        ),
      );

  group('DebugTimelineEventTile shows one step', () {
    testWidgets('should show the title, detail, time and kind icon', (
      tester,
    ) async {
      // Arrange
      final event = DebugTimelineEvent(
        kind: DebugTimelineEventKind.tap,
        at: DateTime(2026, 12, 8, 12, 4, 5, 120),
        title: 'Tap: Continue',
        detail: 'on /checkout',
      );

      // Act
      await pumpTile(tester, event);

      // Assert
      expect(find.text('Tap: Continue'), findsOneWidget);
      expect(find.text('on /checkout'), findsOneWidget);
      expect(find.text('12:04:05.120'), findsOneWidget);
      final icon = tester.widget<Icon>(find.byIcon(Icons.touch_app_outlined));
      expect(icon.color, DkColors.accent);
    });

    testWidgets('should show only the title and time without a detail', (
      tester,
    ) async {
      // Arrange
      final event = DebugTimelineEvent(
        kind: DebugTimelineEventKind.screen,
        at: DateTime(2026, 12, 8, 9, 0, 0),
        title: 'Screen: /home',
      );

      // Act
      await pumpTile(tester, event);

      // Assert
      expect(find.text('Screen: /home'), findsOneWidget);
      expect(find.text('09:00:00.000'), findsOneWidget);
      expect(find.byType(Text), findsNWidgets(2));
    });
  });

  group('DebugTimelineEventKindLook', () {
    test('should give every kind its own icon', () {
      // Arrange

      // Act
      final icons = DebugTimelineEventKind.values.map((kind) => kind.icon);

      // Assert
      expect(icons.toSet(), hasLength(DebugTimelineEventKind.values.length));
    });

    test('should colour errors red', () {
      // Arrange

      // Act
      final errorColor = DebugTimelineEventKind.error.color;

      // Assert
      expect(errorColor, DkColors.error);
    });
  });
}
