import 'package:devscope/src/ui_overrides/widgets/debug_touch_indicator_layer.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const indicator = ValueKey('debug-touch-indicator');
  late int tapCount;

  setUp(() => tapCount = 0);

  Future<void> pumpLayer(WidgetTester tester) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: DebugTouchIndicatorLayer(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => tapCount++,
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );

  group('DebugTouchIndicatorLayer draws a circle under each finger', () {
    testWidgets('should centre a circle on the finger while it is down', (
      tester,
    ) async {
      // Arrange
      await pumpLayer(tester);

      // Act
      final gesture = await tester.startGesture(const Offset(100, 150));
      await tester.pump();

      // Assert
      expect(find.byKey(indicator), findsOneWidget);
      expect(tester.getCenter(find.byKey(indicator)), const Offset(100, 150));
      expect(
        tester.getSize(find.byKey(indicator)),
        const Size.square(DebugTouchIndicatorLayer.indicatorDiameter),
      );
      await gesture.up();
    });

    testWidgets('should follow the finger as it moves', (tester) async {
      // Arrange
      await pumpLayer(tester);
      final gesture = await tester.startGesture(const Offset(100, 150));
      await tester.pump();

      // Act
      await gesture.moveTo(const Offset(200, 250));
      await tester.pump();

      // Assert
      expect(tester.getCenter(find.byKey(indicator)), const Offset(200, 250));
      await gesture.up();
    });

    testWidgets('should draw one circle per finger', (tester) async {
      // Arrange
      await pumpLayer(tester);

      // Act
      final first = await tester.startGesture(const Offset(100, 100));
      final second = await tester.startGesture(const Offset(300, 300));
      await tester.pump();

      // Assert
      expect(find.byKey(indicator), findsNWidgets(2));
      await first.up();
      await second.up();
    });

    testWidgets('should remove the circle when the finger lifts or cancels', (
      tester,
    ) async {
      // Arrange
      await pumpLayer(tester);
      final lifted = await tester.startGesture(const Offset(100, 100));
      final cancelled = await tester.startGesture(const Offset(300, 300));
      await tester.pump();

      // Act
      await lifted.up();
      await cancelled.cancel();
      await tester.pump();

      // Assert
      expect(find.byKey(indicator), findsNothing);
    });

    testWidgets('should still let the tap reach the app', (tester) async {
      // Arrange
      await pumpLayer(tester);

      // Act
      await tester.tapAt(const Offset(100, 100));
      await tester.pump();

      // Assert
      expect(tapCount, 1);
    });
  });
}
