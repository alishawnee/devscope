import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:devscope/src/shared/debug_screen_capture.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_cut_text_layer.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_layout_grid_painter.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_screen_size_frame.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_tap_target_audit_layer.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_touch_indicator_layer.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_widget_inspector_layer.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Applies [DebugUiOverrides] to the whole app. It sits in
/// `MaterialApp.builder`, below the app's own media query and
/// localizations, so its text scale and direction win. With nothing
/// overridden it returns [child] untouched, under the repaint boundary the
/// bug report screenshots (unless one above, a `DebugAppRestartScope`'s,
/// already holds it). When the kit is off it returns [child] alone.
///
/// Turning an override on or off wraps the app in more or fewer widgets.
/// The app sits under a global key, so it moves into the new wrapping with
/// its state (routes, toasts, form fields) instead of being rebuilt.
class DebugUiOverridesScope extends StatefulWidget {
  const DebugUiOverridesScope({super.key, required this.child, this.overrides});

  final Widget child;

  /// [DebugUiOverrides.instance] when null.
  final DebugUiOverrides? overrides;

  @override
  State<DebugUiOverridesScope> createState() => _DebugUiOverridesScopeState();
}

class _DebugUiOverridesScopeState extends State<DebugUiOverridesScope> {
  final GlobalKey appKey = GlobalKey(debugLabel: 'debugUiOverridesApp');
  final Listenable panelChanges = Listenable.merge([
    DebugPanelState.isOpen,
    DebugPanelOpener.isUnlocking,
    DebugPanelOpener.isCapturing,
  ]);

  @override
  void initState() {
    super.initState();
    if (DebugKit.isEnabled) panelChanges.addListener(rebuildOutsideBuild);
  }

  @override
  void dispose() {
    panelChanges.removeListener(rebuildOutsideBuild);
    super.dispose();
  }

  /// The panel can close while routes are built.
  void rebuildOutsideBuild() => debugRunOutsideBuild(() {
    if (mounted) setState(() {});
  });

  @override
  Widget build(BuildContext context) {
    if (!DebugKit.isEnabled) return widget.child;
    final uiOverrides = widget.overrides ?? DebugUiOverrides.instance;
    return ListenableBuilder(
      listenable: uiOverrides,
      child: KeyedSubtree(
        key: appKey,
        child: DebugAppScreenshotBoundary(child: widget.child),
      ),
      builder: (context, app) {
        var result = app!;
        if (uiOverrides.isGridShown) {
          result = Stack(
            textDirection: TextDirection.ltr,
            children: [
              result,
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: DebugLayoutGridPainter()),
                ),
              ),
            ],
          );
        }
        // Not while the panel is open or asks for its PIN: on a tablet shrunk
        // to fit a phone, no one could read it.
        final isPanelShown =
            DebugPanelState.isOpen.value || DebugPanelOpener.isUnlocking.value;
        final screenSize = isPanelShown ? null : uiOverrides.screenSize;
        if (screenSize != null) {
          result = DebugScreenSizeFrame(
            screenSize: screenSize,
            onExit: () => uiOverrides.setScreenSize(null),
            // Not in the bug report's picture.
            hidesExit: DebugPanelOpener.isCapturing.value,
            child: result,
          );
        }
        final textScale = uiOverrides.textScale;
        if (textScale != null) {
          result = MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: result,
          );
        }
        final forcedDirection = uiOverrides.forcedDirection;
        if (forcedDirection != null) {
          result = Directionality(
            textDirection: forcedDirection,
            child: result,
          );
        }
        final colorMatrix = uiOverrides.colorVision.colorMatrix;
        if (colorMatrix != null) {
          result = ColorFiltered(
            colorFilter: ColorFilter.matrix(colorMatrix),
            child: result,
          );
        }
        if (uiOverrides.isPerformanceOverlayShown) {
          result = Stack(
            textDirection: TextDirection.ltr,
            children: [
              result,
              Positioned(
                top: MediaQuery.paddingOf(context).top,
                left: 0,
                right: 0,
                child: IgnorePointer(child: PerformanceOverlay.allEnabled()),
              ),
            ],
          );
        }
        if (uiOverrides.isScreenReaderViewShown) {
          result = SemanticsDebugger(child: result);
        }
        if (uiOverrides.isCutTextShown) {
          result = DebugCutTextLayer(
            isBannerRaised: uiOverrides.isTapTargetAuditShown,
            child: result,
          );
        }
        if (uiOverrides.isTapTargetAuditShown) {
          result = DebugTapTargetAuditLayer(
            appScale: screenSize?.scaleOn(MediaQuery.sizeOf(context)) ?? 1,
            child: result,
          );
        }
        if (uiOverrides.areTouchesShown) {
          result = DebugTouchIndicatorLayer(child: result);
        }
        if (uiOverrides.isInspectorOn) {
          result = DebugWidgetInspectorLayer(
            onExit: () => uiOverrides.setInspectorOn(false),
            child: result,
          );
        }
        return result;
      },
    );
  }
}
