import 'package:devscope/src/ui_overrides/debug_color_vision.dart';
import 'package:devscope/src/ui_overrides/debug_screen_size.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides_scope.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_layout_grid_painter.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<_ReadingProbeState> pumpScope(
    WidgetTester tester,
    DebugUiOverrides overrides,
  ) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DebugUiOverridesScope(
            overrides: overrides,
            child: const _ReadingProbe(),
          ),
        ),
      ),
    );
    return tester.state<_ReadingProbeState>(find.byType(_ReadingProbe));
  }

  group('DebugUiOverridesScope applies the overrides to the app', () {
    testWidgets('should leave the app untouched with nothing overridden', (
      tester,
    ) async {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {});

      // Act
      final probe = await pumpScope(tester, overrides);

      // Assert
      expect(probe.textScale, 1);
      expect(probe.textDirection, TextDirection.ltr);
      expect(find.byType(ColorFiltered), findsNothing);
    });

    testWidgets('should scale the text when a text scale is set', (
      tester,
    ) async {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {})
        ..setTextScale(2);

      // Act
      final probe = await pumpScope(tester, overrides);

      // Assert
      expect(probe.textScale, 2);
    });

    testWidgets('should scale the text on another screen size too', (
      tester,
    ) async {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {})
        ..setScreenSize(DebugScreenSize.tablet)
        ..setTextScale(2);

      // Act
      final probe = await pumpScope(tester, overrides);

      // Assert
      expect(probe.textScale, 2);
    });

    testWidgets('should lay the app out right to left when forced', (
      tester,
    ) async {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {})
        ..setForcedDirection(TextDirection.rtl);

      // Act
      final probe = await pumpScope(tester, overrides);

      // Assert
      expect(probe.textDirection, TextDirection.rtl);
    });

    testWidgets(
      'should keep the app state when an override changes the wrapping',
      (tester) async {
        // Arrange
        final overrides = DebugUiOverrides(repaintEverything: () {});
        final probe = await pumpScope(tester, overrides);
        probe.buildCount = 0;
        final probeState = tester.state<_ReadingProbeState>(
          find.byType(_ReadingProbe),
        );

        // Act
        overrides.setColorVision(DebugColorVision.grayscale);
        await tester.pump();

        // Assert
        expect(
          tester.state<_ReadingProbeState>(find.byType(_ReadingProbe)),
          same(probeState),
        );
      },
    );

    testWidgets('should filter the colors for a color vision simulation', (
      tester,
    ) async {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {})
        ..setColorVision(DebugColorVision.deuteranopia);

      // Act
      await pumpScope(tester, overrides);

      // Assert
      expect(find.byType(ColorFiltered), findsOneWidget);
    });

    testWidgets('should draw the spacing grid over the app when shown', (
      tester,
    ) async {
      // Arrange
      final overrides = DebugUiOverrides(repaintEverything: () {})
        ..setGridShown(true);

      // Act
      await pumpScope(tester, overrides);

      // Assert
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is DebugLayoutGridPainter,
        ),
        findsOneWidget,
      );
    });
  });
}

class _ReadingProbe extends StatefulWidget {
  const _ReadingProbe();

  @override
  State<_ReadingProbe> createState() => _ReadingProbeState();
}

class _ReadingProbeState extends State<_ReadingProbe> {
  double textScale = 0;
  TextDirection? textDirection;
  int buildCount = 0;

  @override
  Widget build(BuildContext context) {
    buildCount++;
    textScale = MediaQuery.textScalerOf(context).scale(1);
    textDirection = Directionality.of(context);
    return const SizedBox.shrink();
  }
}
