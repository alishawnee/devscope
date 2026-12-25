import 'dart:ui';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/performance/debug_frame_sample.dart';
import 'package:devscope/src/performance/debug_performance_metrics.dart';
import 'package:devscope/src/performance/debug_performance_rows.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DebugFrameSample frame({
    int buildMilliseconds = 5,
    int rasterMilliseconds = 5,
    String? screen,
  }) => DebugFrameSample(
    finishedAt: DateTime(2026, 12, 8, 10, 30, 15, 250),
    buildDuration: Duration(milliseconds: buildMilliseconds),
    rasterDuration: Duration(milliseconds: rasterMilliseconds),
    screen: screen,
  );

  group('DebugPerformanceMetrics counts frames and keeps the slow ones', () {
    test('should count every frame and only the slow ones as slow', () {
      // Arrange
      final metrics = DebugPerformanceMetrics();

      // Act
      metrics
        ..recordFrame(frame())
        ..recordFrame(frame(buildMilliseconds: 30))
        ..recordFrame(frame(rasterMilliseconds: 20));

      // Assert
      expect(metrics.frameCount, 3);
      expect(metrics.slowFrameCount, 2);
      expect(metrics.slowFrames, hasLength(2));
    });

    test('should average the build and raster times of recent frames', () {
      // Arrange
      final metrics = DebugPerformanceMetrics()
        ..recordFrame(frame(buildMilliseconds: 4, rasterMilliseconds: 10))
        ..recordFrame(frame(buildMilliseconds: 8, rasterMilliseconds: 20));

      // Act
      final averages = metrics.recentAverages;

      // Assert
      expect(averages!.build, const Duration(milliseconds: 6));
      expect(averages.raster, const Duration(milliseconds: 15));
    });

    test('should keep at most the slow-frame capacity', () {
      // Arrange
      final metrics = DebugPerformanceMetrics();

      // Act
      for (
        var index = 0;
        index < DebugPerformanceMetrics.slowFrameCapacity + 10;
        index++
      ) {
        metrics.recordFrame(frame(buildMilliseconds: 40));
      }

      // Assert
      expect(
        metrics.slowFrames,
        hasLength(DebugPerformanceMetrics.slowFrameCapacity),
      );
      expect(
        metrics.slowFrameCount,
        DebugPerformanceMetrics.slowFrameCapacity + 10,
      );
    });

    test('should forget the slow frames when cleared', () {
      // Arrange
      final metrics = DebugPerformanceMetrics()
        ..recordFrame(frame(buildMilliseconds: 40));

      // Act
      metrics.clearSlowFrames();

      // Assert
      expect(metrics.slowFrames, isEmpty);
      expect(metrics.slowFrameCount, 0);
    });
  });

  group('DebugPerformanceMetrics names the screen of each frame', () {
    FrameTiming slowTiming({int frameNumber = -1, int wallTime = 0}) =>
        FrameTiming(
          vsyncStart: 0,
          buildStart: 0,
          buildFinish: 30000,
          rasterStart: 30000,
          rasterFinish: 35000,
          rasterFinishWallTime: wallTime,
          frameNumber: frameNumber,
        );

    test('should name the screen shown then, not when the timings come', () {
      // Arrange
      final metrics = DebugPerformanceMetrics()
        ..noteScreen('/home', frameNumber: 1)
        ..noteScreen('/home', frameNumber: 2)
        ..noteScreen('/cart', frameNumber: 5);

      // Act
      metrics.recordTimings([
        slowTiming(frameNumber: 4),
        slowTiming(frameNumber: 5),
        slowTiming(),
      ]);

      // Assert
      expect(
        [for (final frame in metrics.slowFrames.reversed) frame.screen],
        ['/home', '/cart', '/cart'],
      );
    });

    test('should mark the frames of a weak device, even once it is off', () {
      // Arrange
      final metrics = DebugPerformanceMetrics()
        ..noteScreen('/home', frameNumber: 1)
        ..noteScreen('/home', frameNumber: 3, slowdown: 4)
        ..noteScreen('/home', frameNumber: 5);

      // Act
      metrics.recordTimings([
        slowTiming(frameNumber: 2),
        slowTiming(frameNumber: 4),
        slowTiming(frameNumber: 5),
      ]);

      // Assert
      expect(
        [for (final frame in metrics.slowFrames.reversed) frame.slowdown],
        [1, 4, 1],
      );
    });

    test("should keep the frame's own time where the platform says it", () {
      // Arrange
      final now = DateTime(2026, 12, 8, 10, 30);
      final finishedAt = DateTime(2026, 12, 8, 10, 29, 59, 200);
      final metrics = DebugPerformanceMetrics(clock: () => now);

      // Act
      metrics.recordTimings([
        slowTiming(wallTime: finishedAt.microsecondsSinceEpoch),
        slowTiming(),
      ]);

      // Assert
      expect(
        [for (final frame in metrics.slowFrames.reversed) frame.finishedAt],
        [finishedAt, now],
      );
    });

    test('should count one screen whatever its ids and query', () {
      // Arrange
      final metrics = DebugPerformanceMetrics();

      // Act
      for (final screen in ['/orders/1', '/orders/2?tab=items', '/orders']) {
        metrics.recordFrame(frame(buildMilliseconds: 40, screen: screen));
      }

      // Assert
      expect(
        [for (final item in metrics.slowScreens) (item.screen, item.count)],
        [('/orders/{id}', 2), ('/orders', 1)],
      );
    });

    test('should list the screens with the most slow frames first', () {
      // Arrange
      final metrics = DebugPerformanceMetrics()
        ..recordFrame(frame(buildMilliseconds: 90, screen: '/home'))
        ..recordFrame(frame(buildMilliseconds: 20, screen: '/cart'))
        ..recordFrame(frame(rasterMilliseconds: 40, screen: '/cart'))
        ..recordFrame(frame(screen: '/fast'))
        ..recordFrame(frame(buildMilliseconds: 50));

      // Act
      final rows = debugSlowScreenRows(metrics);

      // Assert
      expect(rows.entries.map((row) => '${row.key}: ${row.value}'), [
        '/cart: 2 slow, longest 40.0 ms',
        '/home: 1 slow, longest 90.0 ms',
      ]);
    });

    testWidgets('should follow the route, and leave out the panel', (
      tester,
    ) async {
      // Arrange
      var location = '/home';
      addTearDown(DevScope.reset);
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          currentRouteLocation: () => location,
        ),
      );
      final metrics = DebugPerformanceMetrics()..start();
      addTearDown(metrics.stop);
      Future<String?> screenOfNextFrame() async {
        tester.binding.scheduleFrame();
        await tester.pump();
        metrics.recordTimings([slowTiming()]);
        return metrics.slowFrames.first.screen;
      }

      // Act
      final atHome = await screenOfNextFrame();
      location = '/cart';
      final atCart = await screenOfNextFrame();
      DebugPanelState.isOpen.value = true;
      final framesBefore = metrics.frameCount;
      await screenOfNextFrame();
      final framesAfter = metrics.frameCount;
      DebugPanelState.isOpen.value = false;

      // Assert
      expect(atHome, '/home');
      expect(atCart, '/cart');
      expect(framesAfter, framesBefore);
    });

    testWidgets('should stay silent while the router is not ready', (
      tester,
    ) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      addTearDown(DevScope.reset);
      DevScope.configure(
        DevScopeConfig(
          talker: talker,
          opensOnShake: false,
          currentRouteLocation: () => throw StateError('no router yet'),
        ),
      );

      // Act
      tester.binding.scheduleFrame();
      await tester.pump();

      // Assert
      expect(
        talker.history.map((line) => line.generateTextMessage()).join('\n'),
        isNot(contains('currentRouteLocation')),
      );
    });
  });

  group('the performance rows describe frames and memory', () {
    test('should say the startup was not measured before the first frame', () {
      // Arrange
      final metrics = DebugPerformanceMetrics();

      // Act
      final rows = debugFrameRows(metrics);

      // Assert
      expect(rows['Startup (main to first frame)'], 'not measured');
      expect(rows['Frames seen'], '0');
    });

    test('should describe the memory and image cache sizes', () {
      // Arrange

      // Act
      final rows = debugMemoryRows(
        currentResidentBytes: 150 * 1024 * 1024,
        peakResidentBytes: 200 * 1024 * 1024,
        imageCacheCount: 12,
        imageCacheBytes: 2 * 1024 * 1024,
        imageCacheMaximumBytes: 100 * 1024 * 1024,
        liveImageCount: 3,
      );

      // Assert
      expect(rows['Image cache'], startsWith('12 images, '));
      expect(rows['Live images'], '3');
    });

    test('should name a slow frame by its time and its two durations', () {
      // Arrange
      final slowFrame = frame(buildMilliseconds: 25, rasterMilliseconds: 7);

      // Act
      final row = debugSlowFrameRow(slowFrame);

      // Assert
      expect(row.key, '10:30:15.250');
      expect(row.value, 'build 25.0 ms, raster 7.0 ms');
    });

    test('should keep every slow frame of a batch with the same time', () {
      // Arrange
      final batch = [
        for (final build in [25, 30, 35])
          frame(buildMilliseconds: build, rasterMilliseconds: 7),
      ];

      // Act
      final rows = debugSlowFrameRows(batch);

      // Assert
      expect(rows, {
        '10:30:15.250': 'build 25.0 ms, raster 7.0 ms',
        '10:30:15.250 (2)': 'build 30.0 ms, raster 7.0 ms',
        '10:30:15.250 (3)': 'build 35.0 ms, raster 7.0 ms',
      });
    });
  });
}
