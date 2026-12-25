import 'package:devscope/devscope.dart';
import 'package:devscope/src/clock/debug_clock_module.dart';
import 'package:devscope/src/clock/debug_clock_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  late DebugClock clock;

  setUp(
    () => clock = DebugClock(readRealTime: () => DateTime(2026, 12, 24, 20)),
  );
  tearDown(DevScope.reset);

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TestApp(home: DebugClockScreen(clock: clock)));
    await tester.pumpAndSettle();
  }

  test('should show the tool only to an app that reads the clock', () {
    // Arrange
    const module = DebugClockModule();
    final isAvailableBefore = module.isAvailable;

    // Act
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        usesDebugClock: true,
      ),
    );

    // Assert
    expect(isAvailableBefore, isFalse);
    expect(module.isAvailable, isTrue);
  });

  testWidgets('should move the time, then go back to the real one', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await tester.tap(find.text('+1 day'));
    await tester.tap(find.text('+1 h'));
    await tester.pumpAndSettle();
    final isMovedShown = find.text('2026-12-25 21:00:00').evaluate().isNotEmpty;
    final isOffsetShown = find.text('1 d 1 h ahead').evaluate().isNotEmpty;
    await tester.tap(find.byTooltip('Back to the real time'));
    await tester.pumpAndSettle();

    // Assert
    expect(isMovedShown, isTrue);
    expect(isOffsetShown, isTrue);
    expect(find.text('2026-12-24 20:00:00'), findsOneWidget);
    expect(clock.isMoved, isFalse);
  });

  testWidgets('should move to the picked date and time', (tester) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await tester.tap(find.text('Pick a date and time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('28'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Assert
    expect(clock.current, DateTime(2026, 12, 28, 20));
  });

  testWidgets('should change nothing when the picker is cancelled', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await tester.tap(find.text('Pick a date and time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Assert
    expect(clock.isMoved, isFalse);
  });
}
