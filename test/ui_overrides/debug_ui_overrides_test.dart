import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/ui_overrides/debug_color_vision.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    debugPaintSizeEnabled = false;
    timeDilation = 1;
  });

  group('DebugUiOverrides holds the look overrides', () {
    test('should start with nothing overridden', () {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {});

      // Act
      final isActive = overrides.isActive;

      // Assert
      expect(isActive, isFalse);
    });

    test('should turn on and notify when a text scale is set', () {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {});
      var notificationCount = 0;
      overrides.addListener(() => notificationCount++);

      // Act
      overrides.setTextScale(2);

      // Assert
      expect(overrides.textScale, 2);
      expect(overrides.isActive, isTrue);
      expect(notificationCount, 1);
    });

    test('should paint layout bounds and repaint the app when shown', () {
      // Arrange
      var repaintCount = 0;
      final overrides = DebugUiOverrides(
        repaintEverything: () => repaintCount++,
      );

      // Act
      overrides.setLayoutBoundsShown(true);

      // Assert
      expect(debugPaintSizeEnabled, isTrue);
      expect(repaintCount, 1);
    });

    test('should slow every animation down when slow animations are on', () {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {});

      // Act
      overrides.setAnimationsSlow(true);

      // Assert
      expect(timeDilation, DebugUiOverrides.slowAnimationFactor);
    });

    test('should undo every override and Flutter flag when reset', () {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {})
        ..setTextScale(1.6)
        ..setForcedDirection(TextDirection.rtl)
        ..setColorVision(DebugColorVision.tritanopia)
        ..setGridShown(true)
        ..setPerformanceOverlayShown(true)
        ..setLayoutBoundsShown(true)
        ..setAnimationsSlow(true);

      // Act
      overrides.reset();

      // Assert
      expect(overrides.isActive, isFalse);
      expect(debugPaintSizeEnabled, isFalse);
      expect(timeDilation, 1);
    });
  });

  group('DebugColorVision gives a color matrix per simulation', () {
    test('should have no matrix for normal vision', () {
      // Arrange

      // Act
      final matrix = DebugColorVision.normal.colorMatrix;

      // Assert
      expect(matrix, isNull);
    });

    for (final colorVision in DebugColorVision.values.skip(1)) {
      test('should give a 4 by 5 matrix for ${colorVision.label}', () {
        // Arrange

        // Act
        final matrix = colorVision.colorMatrix;

        // Assert
        expect(matrix, hasLength(20));
        expect(matrix!.sublist(15), [0, 0, 0, 1, 0]);
      });
    }
  });

  group('DebugUiOverrides in a QA build', () {
    test('should keep the tools that need a debug build off', () {
      // Arrange
      DebugQaBuild.isQaBuildOverride = true;
      addTearDown(() => DebugQaBuild.isQaBuildOverride = null);
      final overrides = DebugUiOverrides(repaintEverything: () {});

      // Act
      overrides
        ..setInspectorOn(true)
        ..setLayoutBoundsShown(true)
        ..setOversizedImagesShown(true)
        ..setRepaintsShown(true);

      // Assert
      expect(overrides.isActive, isFalse);
    });
  });
}
