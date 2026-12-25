import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a kit store fed during a build notifies after the frame', () {
    testWidgets('should not fail when a screen is recorded mid-build', (
      tester,
    ) async {
      // Arrange
      final timeline = DebugTimeline();
      addTearDown(timeline.dispose);
      final isRecording = ValueNotifier(false);

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              ListenableBuilder(
                listenable: timeline,
                builder: (context, _) => Text('${timeline.events.length}'),
              ),
              ValueListenableBuilder(
                valueListenable: isRecording,
                builder: (context, shouldRecord, _) {
                  if (shouldRecord) {
                    timeline.record(DebugTimelineEventKind.screen, '/home');
                  }
                  return const SizedBox.shrink();
                },
              ),
            ],
          ),
        ),
      );
      isRecording.value = true;
      await tester.pump();
      await tester.pump();

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.text('1'), findsOneWidget);
    });

    test('should notify at once outside a build', () {
      // Arrange
      final networkLog = DebugNetworkLog(capacity: 5);
      addTearDown(networkLog.dispose);
      var notificationCount = 0;
      networkLog.addListener(() => notificationCount++);

      // Act
      networkLog.clear();

      // Assert
      expect(notificationCount, 1);
    });
  });
}
