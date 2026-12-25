import 'package:devscope/devscope.dart';
import 'package:devscope/src/performance/debug_frame_sample.dart';
import 'package:devscope/src/performance/debug_performance_metrics.dart';
import 'package:devscope/src/performance/debug_performance_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  late DebugUiOverrides overrides;
  late DebugPerformanceMetrics metrics;
  late int appCacheClearCount;

  DebugFrameSample slowFrame(int second) => DebugFrameSample(
    finishedAt: DateTime(2026, 12, 8, 10, 30, second, 250),
    buildDuration: const Duration(milliseconds: 40),
    rasterDuration: const Duration(milliseconds: 5),
  );

  setUp(() {
    overrides = DebugUiOverrides(repaintEverything: () {});
    metrics = DebugPerformanceMetrics();
    appCacheClearCount = 0;
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        clearImageCaches: () async => appCacheClearCount++,
      ),
    );
  });

  tearDown(DevScope.reset);

  // The screen refreshes every second, so it is pumped, never settled.
  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 6000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        home: DebugPerformanceScreen(uiOverrides: overrides, metrics: metrics),
      ),
    );
  }

  testWidgets('should open the weak device', (tester) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await tester.tap(find.text('Weak device'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Assert
    expect(find.text('4x slower'), findsOneWidget);
  });

  testWidgets('should mark the slow frames of a weak device', (tester) async {
    // Arrange
    for (final slowdown in [1, 4]) {
      metrics.recordFrame(
        DebugFrameSample(
          finishedAt: DateTime(2026, 12, 25, 10, 30, slowdown),
          buildDuration: const Duration(milliseconds: 40),
          rasterDuration: const Duration(milliseconds: 5),
          screen: '/home',
          slowdown: slowdown,
        ),
      );
    }

    // Act
    await pumpScreen(tester);

    // Assert
    expect(
      find.textContaining('/home (weak device, 4x slower)'),
      findsOneWidget,
    );
    expect(find.textContaining('Weak device: 4x slower'), findsOneWidget);
    expect(metrics.slowScreens.map((screen) => screen.count), [1, 1]);
  });

  testWidgets('should open the closed pages still in memory', (tester) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await tester.tap(find.text('Closed pages still in memory'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Assert
    expect(find.textContaining('No page was closed yet'), findsOneWidget);
  });

  group('DebugPerformanceScreen lists the slow frames', () {
    testWidgets('should say none yet when no frame was slow', (tester) async {
      // Arrange

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.text('None yet.'), findsOneWidget);
      expect(find.textContaining('Frames seen: 0'), findsOneWidget);
    });

    testWidgets('should show a slow frame by its time and durations', (
      tester,
    ) async {
      // Arrange
      metrics.recordFrame(slowFrame(15));

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.text('None yet.'), findsNothing);
      expect(find.textContaining('10:30:15.250'), findsOneWidget);
      expect(find.textContaining('Frames seen: 1'), findsOneWidget);
    });

    testWidgets('should show the slow screens', (tester) async {
      // Arrange
      metrics.recordFrame(
        DebugFrameSample(
          finishedAt: DateTime(2026, 12, 8),
          buildDuration: const Duration(milliseconds: 40),
          rasterDuration: const Duration(milliseconds: 5),
          screen: '/cart',
        ),
      );

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.text('Slow screens'), findsOneWidget);
      expect(
        find.textContaining('/cart: 1 slow, longest 40.0 ms'),
        findsOneWidget,
      );
    });

    testWidgets('should list at most the newest 30 slow frames', (
      tester,
    ) async {
      // Arrange
      for (var second = 0; second < 35; second++) {
        metrics.recordFrame(slowFrame(second));
      }

      // Act
      await pumpScreen(tester);

      // Assert
      expect(
        find.textContaining(', raster '),
        findsNWidgets(DebugPerformanceScreen.shownSlowFrames),
      );
      expect(find.textContaining('10:30:34.250'), findsOneWidget);
      expect(find.textContaining('10:30:04.250'), findsNothing);
    });

    testWidgets('should forget the slow frames at once on Clear slow frames', (
      tester,
    ) async {
      // Arrange
      metrics.recordFrame(slowFrame(15));
      await pumpScreen(tester);

      // Act
      await tester.tap(find.byTooltip('Clear slow frames'));
      await tester.pump();

      // Assert
      expect(metrics.slowFrames, isEmpty);
      expect(find.text('None yet.'), findsOneWidget);
    });

    testWidgets('should pick up new slow frames on the next refresh', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);
      metrics.recordFrame(slowFrame(15));

      // Act
      await tester.pump(const Duration(seconds: 1));

      // Assert
      expect(find.text('None yet.'), findsNothing);
      expect(find.textContaining('10:30:15.250'), findsOneWidget);
    });
  });

  group('DebugPerformanceScreen actions', () {
    testWidgets('should toggle the performance overlay and update at once', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.byTooltip('Show the performance overlay'));
      await tester.pump();

      // Assert
      expect(overrides.isPerformanceOverlayShown, isTrue);
      expect(find.byTooltip('Hide the performance overlay'), findsOneWidget);
    });

    testWidgets('should clear the image caches and confirm it', (tester) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.byTooltip('Clear image cache'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Assert
      expect(appCacheClearCount, 1);
      expect(find.text('Image cache cleared'), findsOneWidget);
    });
  });
}
