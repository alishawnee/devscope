import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/ui_overrides/debug_screen_size.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  group('the UI and accessibility screen changes the overrides', () {
    testWidgets('should set the text scale when a scale chip is tapped', (
      tester,
    ) async {
      // Arrange
      tester.view
        ..physicalSize = const Size(800, 1800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final overrides = DebugUiOverrides(repaintEverything: () {});
      await tester.pumpWidget(
        TestApp(home: DebugUiOverridesScreen(uiOverrides: overrides)),
      );
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('2.0x'));
      await tester.pumpAndSettle();

      // Assert
      expect(overrides.textScale, 2);
    });

    testWidgets('should set the screen size when its chip is tapped', (
      tester,
    ) async {
      // Arrange
      tester.view
        ..physicalSize = const Size(800, 1800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final overrides = DebugUiOverrides(repaintEverything: () {});
      await tester.pumpWidget(
        TestApp(home: DebugUiOverridesScreen(uiOverrides: overrides)),
      );
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Tablet (820 × 1180)'));
      await tester.pumpAndSettle();
      final chosen = overrides.screenSize;
      overrides.reset();

      // Assert
      expect(chosen, DebugScreenSize.tablet);
      expect(overrides.screenSize, isNull);
      expect(overrides.isActive, isFalse);
    });

    testWidgets('should force right to left when its chip is tapped', (
      tester,
    ) async {
      // Arrange
      tester.view
        ..physicalSize = const Size(800, 1800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final overrides = DebugUiOverrides(repaintEverything: () {});
      await tester.pumpWidget(
        TestApp(home: DebugUiOverridesScreen(uiOverrides: overrides)),
      );
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.text('Right to left'));
      await tester.pumpAndSettle();

      // Assert
      expect(overrides.forcedDirection, TextDirection.rtl);
    });

    testWidgets('should leave out the debug-build tools in a QA build', (
      tester,
    ) async {
      // Arrange
      DebugQaBuild.isQaBuildOverride = true;
      addTearDown(() => DebugQaBuild.isQaBuildOverride = null);
      tester.view
        ..physicalSize = const Size(800, 3000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final overrides = DebugUiOverrides(repaintEverything: () {});

      // Act
      await tester.pumpWidget(
        TestApp(home: DebugUiOverridesScreen(uiOverrides: overrides)),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('Inspect a widget'), findsNothing);
      expect(find.text('Oversized images (drawn inverted)'), findsNothing);
      expect(find.text('Repaint rainbow'), findsNothing);
      expect(find.text('Layout bounds'), findsNothing);
      expect(find.text('Performance overlay'), findsOneWidget);
      expect(find.textContaining('need a debug build'), findsOneWidget);
    });
  });
}
