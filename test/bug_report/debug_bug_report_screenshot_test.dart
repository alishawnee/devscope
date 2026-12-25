import 'dart:ui' as ui;

import 'package:devscope/devscope.dart';
import 'package:devscope/src/bug_report/annotation/debug_annotation_mark.dart';
import 'package:devscope/src/bug_report/annotation/debug_annotation_painter.dart';
import 'package:devscope/src/bug_report/widgets/debug_screenshot_editor.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/shared/debug_screen_capture.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The kept screenshot and the panel state are global: none leaks into
  // the next test.
  tearDown(DevScope.reset);

  group('captureDebugAppScreenshot captures the app under its boundary', () {
    testWidgets('should capture the boundary at the given pixel ratio', (
      tester,
    ) async {
      // Arrange
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: const SizedBox(
              width: 100,
              height: 50,
              child: ColoredBox(color: Color(0xFF00FF00)),
            ),
          ),
        ),
      );

      // Act
      final screenshot = await tester.runAsync(
        () => captureDebugAppScreenshot(
          boundaryKey: boundaryKey,
          devicePixelRatio: 2,
        ),
      );

      // Assert
      expect(screenshot!.width, 200);
      expect(screenshot.height, 100);
      screenshot.dispose();
    });

    testWidgets('should return null without a boundary', (tester) async {
      // Arrange
      final boundaryKey = GlobalKey();

      // Act
      final screenshot = await captureDebugAppScreenshot(
        boundaryKey: boundaryKey,
      );

      // Assert
      expect(screenshot, isNull);
    });
  });

  group('DebugPanelSnapshot keeps only the latest screenshot', () {
    testWidgets('should free the previous screenshot when a new one is kept', (
      tester,
    ) async {
      // Arrange
      final firstScreenshot = await tester.runAsync(
        () => createTestImage(width: 4, height: 4),
      );
      final secondScreenshot = await tester.runAsync(
        () => createTestImage(width: 4, height: 4),
      );
      DebugPanelSnapshot.keepLatest(
        DebugPanelSnapshot(
          capturedAt: DateTime(2026),
          routeLocation: '/home',
          screenshot: firstScreenshot,
        ),
      );

      // Act
      DebugPanelSnapshot.keepLatest(
        DebugPanelSnapshot(
          capturedAt: DateTime(2026),
          routeLocation: '/accounts',
          screenshot: secondScreenshot,
        ),
      );

      // Assert
      expect(firstScreenshot!.debugDisposed, isTrue);
      expect(secondScreenshot!.debugDisposed, isFalse);
      expect(DebugPanelSnapshot.latest?.routeLocation, '/accounts');
    });

    testWidgets('should free the screenshot when the panel closes', (
      tester,
    ) async {
      // Arrange
      addTearDown(DebugPanelState.reset);
      addTearDown(DebugPanelSnapshot.reset);
      final screenshot = await tester.runAsync(
        () => createTestImage(width: 4, height: 4),
      );
      DebugPanelSnapshot.keepLatest(
        DebugPanelSnapshot(
          capturedAt: DateTime(2026),
          routeLocation: '/accounts',
          screenshot: screenshot,
        ),
      );
      DebugPanelState.markOpening();

      // Act
      DebugPanelState.markOpeningEnded();

      // Assert
      expect(screenshot!.debugDisposed, isTrue);
      expect(DebugPanelSnapshot.latest?.screenshot, isNull);
      expect(DebugPanelSnapshot.latest?.routeLocation, '/accounts');
    });
  });

  group('composeDebugAnnotatedScreenshot paints the marks at full size', () {
    testWidgets('should give a PNG as large as the screenshot', (tester) async {
      // Arrange
      final screenshot = await tester.runAsync(
        () => createTestImage(width: 120, height: 80),
      );
      const marks = [
        DebugAnnotationBox(Offset(0.1, 0.1), Offset(0.5, 0.5)),
        DebugAnnotationStroke([Offset(0, 0), Offset(1, 1)]),
      ];

      // Act
      final png = await tester.runAsync(
        () => composeDebugAnnotatedScreenshot(screenshot!, marks),
      );

      // Assert
      final decoded = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(png!);
        return (await codec.getNextFrame()).image;
      });
      expect(decoded!.width, 120);
      expect(decoded.height, 80);
    });
  });

  group('DebugScreenshotEditor turns a drag into a mark', () {
    Future<List<DebugAnnotationMark>> dragOnEditor(
      WidgetTester tester,
      DebugAnnotationTool tool,
    ) async {
      final screenshot = await tester.runAsync(
        () => createTestImage(width: 200, height: 200),
      );
      final marks = <DebugAnnotationMark>[];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 200,
              child: DebugScreenshotEditor(
                screenshot: screenshot!,
                marks: const [],
                tool: tool,
                onMarkAdded: marks.add,
              ),
            ),
          ),
        ),
      );
      await tester.drag(
        find.byType(DebugScreenshotEditor),
        const Offset(50, 50),
      );
      await tester.pump();
      return marks;
    }

    testWidgets('should add a line with the Draw tool', (tester) async {
      // Arrange

      // Act
      final marks = await dragOnEditor(tester, DebugAnnotationTool.draw);

      // Assert
      final stroke = marks.single as DebugAnnotationStroke;
      expect(stroke.points.length, greaterThan(1));
      for (final point in stroke.points) {
        expect(point.dx, inInclusiveRange(0, 1));
        expect(point.dy, inInclusiveRange(0, 1));
      }
    });

    testWidgets('should add a box with the Hide tool', (tester) async {
      // Arrange

      // Act
      final marks = await dragOnEditor(tester, DebugAnnotationTool.hide);

      // Assert
      final box = marks.single as DebugAnnotationBox;
      expect(box.rect.width, greaterThan(0));
      expect(box.rect.height, greaterThan(0));
    });
  });

  testWidgets('DebugScreenshotEditor should draw up and down in a list', (
    tester,
  ) async {
    // Arrange
    final screenshot = await tester.runAsync(
      () => createTestImage(width: 200, height: 200),
    );
    final marks = <DebugAnnotationMark>[];
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ListView(
          controller: scroll,
          children: [
            DebugScreenshotEditor(
              screenshot: screenshot!,
              marks: const [],
              tool: DebugAnnotationTool.hide,
              onMarkAdded: marks.add,
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );

    // Act
    await tester.dragFrom(const Offset(300, 400), const Offset(0, -200));
    await tester.pumpAndSettle();

    // Assert
    expect(scroll.offset, 0);
    expect(marks, hasLength(1));
  });

  group('the app has a screenshot boundary in the usual setup', () {
    testWidgets('should place it with devScopeBuilder\'s overrides scope', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => DebugUiOverridesScope(child: child!),
          home: const Text('app screen'),
        ),
      );

      // Assert
      expect(debugAppScreenshotBoundaryKey.currentContext, isNotNull);
    });

    testWidgets('should place it once when the app restarts in place', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        DebugAppRestartScope(
          builder: () => MaterialApp(
            builder: (context, child) => DebugUiOverridesScope(child: child!),
            home: const Text('app screen'),
          ),
        ),
      );

      // Assert
      expect(tester.takeException(), isNull);
      expect(debugAppScreenshotBoundaryKey.currentContext, isNotNull);
    });
  });
}
