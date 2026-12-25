import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
import 'package:devscope/src/panel/shake/debug_shake_detector.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  group('the shake detector fires on a firm shake only', () {
    late DateTime now;
    late int shakeCount;
    late bool isPanelOpen;
    late DebugShakeDetector detector;

    setUp(() {
      now = DateTime(2026, 12, 9, 10);
      shakeCount = 0;
      isPanelOpen = false;
      detector = DebugShakeDetector(
        onShake: () => shakeCount++,
        events: const Stream.empty(),
        isPaused: () => isPanelOpen,
        clock: () => now,
      );
    });

    void read(double strength) =>
        detector.handleEvent(UserAccelerometerEvent(strength, 0, 0, now));

    /// One swing of a shake: a strong reading, then back to rest.
    void jolt(double strength, {Duration after = Duration.zero}) {
      now = now.add(after);
      read(strength);
      read(0);
    }

    test('should fire after two strong jolts close together', () {
      // Arrange
      jolt(20);

      // Act
      jolt(20, after: const Duration(milliseconds: 200));

      // Assert
      expect(shakeCount, 1);
    });

    test('should not fire on a single jolt', () {
      // Arrange

      // Act
      jolt(30);

      // Assert
      expect(shakeCount, 0);
    });

    test('should not fire on gentle movement', () {
      // Arrange

      // Act
      for (var step = 0; step < 10; step++) {
        jolt(5, after: const Duration(milliseconds: 50));
      }

      // Assert
      expect(shakeCount, 0);
    });

    test('should not fire when the jolts are too far apart', () {
      // Arrange
      jolt(20);

      // Act
      jolt(20, after: const Duration(seconds: 1));

      // Assert
      expect(shakeCount, 0);
    });

    test('should fire once for one long shake', () {
      // Arrange

      // Act
      for (var step = 0; step < 8; step++) {
        jolt(20, after: const Duration(milliseconds: 100));
      }

      // Assert
      expect(shakeCount, 1);
    });

    test('should fire again after the cooldown', () {
      // Arrange
      jolt(20);
      jolt(20, after: const Duration(milliseconds: 100));

      // Act
      jolt(20, after: const Duration(seconds: 3));
      jolt(20, after: const Duration(milliseconds: 100));

      // Assert
      expect(shakeCount, 2);
    });

    test('should not fire on a reading that stays strong', () {
      // Arrange

      // Act
      for (var step = 0; step < 20; step++) {
        now = now.add(const Duration(milliseconds: 100));
        read(20);
      }

      // Assert
      expect(shakeCount, 0);
    });

    test('should ignore the jolts while the sensor settles after start', () {
      // Arrange
      final settlingDetector = DebugShakeDetector(
        onShake: () => shakeCount++,
        events: const Stream<UserAccelerometerEvent>.empty(),
        clock: () => now,
      )..start();
      void settlingJolt() {
        now = now.add(const Duration(milliseconds: 200));
        settlingDetector
          ..handleEvent(UserAccelerometerEvent(20, 0, 0, now))
          ..handleEvent(UserAccelerometerEvent(0, 0, 0, now));
      }

      // Act
      settlingJolt();
      settlingJolt();

      // Assert
      expect(shakeCount, 0);
      settlingDetector.stop();
    });

    test('should count a swing the other way as a new jolt', () {
      // Arrange
      read(20);

      // Act
      now = now.add(const Duration(milliseconds: 100));
      detector.handleEvent(UserAccelerometerEvent(-20, 0, 0, now));

      // Assert
      expect(shakeCount, 1);
    });

    test('should ignore the jolts while the sensor settles after resume', () {
      // Arrange
      now = now.add(const Duration(seconds: 5));
      detector.restartWarmUp();

      // Act
      jolt(20, after: const Duration(milliseconds: 100));
      jolt(20, after: const Duration(milliseconds: 100));

      // Assert
      expect(shakeCount, 0);
    });

    test('should not fire while the panel is open', () {
      // Arrange
      isPanelOpen = true;

      // Act
      jolt(20);
      jolt(20, after: const Duration(milliseconds: 200));

      // Assert
      expect(shakeCount, 0);
    });

    test('should wait the cooldown again when the panel closes', () {
      // Arrange
      jolt(20);
      jolt(20, after: const Duration(milliseconds: 100));
      now = now.add(const Duration(seconds: 10));

      // Act
      detector.restartCooldown();
      jolt(20, after: const Duration(milliseconds: 100));
      jolt(20, after: const Duration(milliseconds: 100));

      // Assert
      expect(shakeCount, 1);
    });

    test('should stop listening when the sensor fails', () async {
      // Arrange
      final failingDetector = DebugShakeDetector(
        onShake: () {},
        events: Stream.error(StateError('no accelerometer')),
      );

      // Act
      failingDetector.start();
      await Future<void>.delayed(Duration.zero);

      // Assert
      expect(failingDetector.isListening, isFalse);
    });
  });

  group('a shake opens the debug panel', () {
    tearDown(() {
      DebugPanelAttacher.removeBugButton();
      DevScope.reset();
    });

    testWidgets('should open the debug home when the panel is opened', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = GlobalKey<NavigatorState>();
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('app screen')),
        ),
      );
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();

      // Act
      unawaited(DevScope.open());
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsOneWidget);
    });
  });

  group('a failing shake handler does not stop detection', () {
    test('should keep firing after the handler throws', () {
      // Arrange
      var now = DateTime(2026, 12, 9, 10);
      var calls = 0;
      final errors = <Object>[];
      final events = StreamController<UserAccelerometerEvent>();
      late DebugShakeDetector detector;
      runZonedGuarded(() {
        detector = DebugShakeDetector(
          onShake: () {
            calls++;
            throw StateError('route');
          },
          events: events.stream,
          clock: () => now,
        )..start();
      }, (error, _) => errors.add(error));
      // Past the time the sensor settles after start.
      now = now.add(const Duration(seconds: 2));
      void shake() {
        for (var peak = 0; peak < 2; peak++) {
          now = now.add(const Duration(milliseconds: 100));
          detector
            ..handleEvent(UserAccelerometerEvent(20, 0, 0, now))
            ..handleEvent(UserAccelerometerEvent(0, 0, 0, now));
        }
      }

      // Act
      shake();
      now = now.add(const Duration(seconds: 3));
      shake();

      // Assert
      expect(calls, 2);
      expect(detector.isListening, isTrue);
      expect(errors, hasLength(2));
      unawaited(events.close());
    });
  });
}
