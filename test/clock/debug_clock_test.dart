import 'package:devscope/devscope.dart';
import 'package:devscope/src/clock/debug_clock.dart' show debugClockOffsetLabel;
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DevScope.reset();
  });

  group('DebugClock moves its time', () {
    test('should add up the moves and go on from there', () {
      // Arrange
      var realTime = DateTime(2026, 12, 24, 20);
      final clock = DebugClock(readRealTime: () => realTime);

      // Act
      clock
        ..moveBy(const Duration(days: 1))
        ..moveBy(const Duration(hours: -2));
      realTime = realTime.add(const Duration(minutes: 5));

      // Assert
      expect(clock.current, DateTime(2026, 12, 25, 18, 5));
      expect(clock.offset, const Duration(hours: 22));
    });

    test('should move to a time, then back to the real one', () {
      // Arrange
      final realTime = DateTime(2026, 12, 24, 20);
      final clock = DebugClock(readRealTime: () => realTime);
      var changes = 0;
      clock.addListener(() => changes++);

      // Act
      clock.moveTo(DateTime(2030));
      final movedTime = clock.current;
      clock
        ..reset()
        ..reset();

      // Assert
      expect(movedTime, DateTime(2030));
      expect(clock.current, realTime);
      expect(clock.isMoved, isFalse);
      expect(changes, 2);
    });

    test('should stay where it is when a move is out of range', () {
      // Arrange
      final clock = DebugClock()..moveBy(const Duration(days: 1));

      // Act
      void moveTooFar() => clock.moveBy(const Duration(days: 40000));

      // Assert
      expect(moveTooFar, throwsArgumentError);
      expect(clock.offset, const Duration(days: 1));
    });

    test('should leave its moves on the timeline', () {
      // Arrange

      // Act
      DebugClock.instance.moveBy(const Duration(days: 3));

      // Assert
      expect(
        DebugTimeline.instance.newestFirst.first.title,
        'Clock moved: 3 d ahead',
      );
    });
  });

  group('DebugClock.now', () {
    Duration distance() => DebugClock.now().difference(DateTime.now());

    test('should be the moved time', () {
      DebugClock.instance.moveBy(const Duration(days: 1));

      expect(distance().inMinutes, inInclusiveRange(1439, 1440));
    });

    test('should be the real time with the tool hidden', () {
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          hiddenModuleIds: const {'clock'},
        ),
      );
      DebugClock.instance.moveBy(const Duration(days: 1));

      expect(distance().inMinutes, 0);
    });

    test('should be the real time with the kit off', () {
      DebugClock.instance.moveBy(const Duration(days: 1));
      DebugKitRuntime.isEnabledOverride = false;

      expect(distance().inMinutes, 0);
    });
  });

  group('debugClockOffsetLabel', () {
    for (final (offset, label) in [
      (Duration.zero, 'real time'),
      (const Duration(seconds: 20), 'under a minute ahead'),
      (const Duration(minutes: 5), '5 min ahead'),
      (const Duration(hours: -1, minutes: -30), '1 h 30 min behind'),
      (const Duration(days: 1, minutes: 1), '1 d 1 min ahead'),
      (const Duration(hours: 23, minutes: 59, seconds: 59), '1 d ahead'),
    ]) {
      test('should name $offset "$label"', () {
        expect(debugClockOffsetLabel(offset), label);
      });
    }
  });
}
