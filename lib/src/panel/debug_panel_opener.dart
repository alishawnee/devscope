import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/home/debug_home_screen.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/qa/debug_qa_gate.dart';
import 'package:devscope/src/shared/debug_screen_capture.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Opens the debug panel the one way every opener uses (the bug button,
/// `DevScope.open`, a shake): keeps what the app shows now, the screen
/// (unless `DevScopeConfig.capturesScreenshots` is off) and the route, for
/// the bug report, then pushes the debug home.
///
/// Between the two it asks [DebugQaGate]: an inert QA build, or one that
/// talks to production, does not open, and the access gate
/// (`DevScopeConfig.qaAccess`) asks for the PIN or the app's check when
/// it is locked. The screen is captured first, so the gate's page is not
/// in the picture; it is kept only once the panel may open.
abstract final class DebugPanelOpener {
  /// True while the screen is captured, for the one frame the bug button
  /// hides so it is not in the picture.
  static final ValueNotifier<bool> isCapturing = ValueNotifier(false);

  /// True while the access gate is asked: the bug button hides, and a
  /// second open does nothing.
  static final ValueNotifier<bool> isUnlocking = ValueNotifier(false);

  /// Opens the panel on [navigator]. Does nothing when the kit is off, the
  /// panel is open or opening: a second tap would open a second panel.
  static Future<void> open(NavigatorState navigator) async {
    if (!DebugKit.isEnabled ||
        _isOpening ||
        isCapturing.value ||
        isUnlocking.value ||
        DebugPanelState.isOpen.value) {
      return;
    }
    _isOpening = true;
    try {
      await _open(navigator);
    } finally {
      _isOpening = false;
    }
  }

  /// True from a call of [open] until it has opened the home or given up.
  static bool _isOpening = false;

  static Future<void> _open(NavigatorState navigator) async {
    final location = DebugCurrentRoute.read();
    DebugCurrentRoute.remember(location);
    final snapshot = await _snapshot(navigator, location ?? 'unknown');
    if (!await _mayOpen(navigator)) {
      // Not kept for a bug report: free its memory now.
      snapshot?.screenshot?.dispose();
      return;
    }
    if (snapshot != null) DebugPanelSnapshot.keepLatest(snapshot);
    DebugHomeScreen.open(navigator);
  }

  /// Whether the home may open on [navigator]: it is still there, and the
  /// access gate, when there is one, lets the tester in.
  static Future<bool> _mayOpen(NavigatorState navigator) async {
    if (!navigator.mounted) return false;
    if (!DebugQaGate.applies) return true;
    isUnlocking.value = true;
    try {
      return await DebugQaGate.allowsOpening(navigator) && navigator.mounted;
    } finally {
      isUnlocking.value = false;
    }
  }

  /// What the app shows now: the route, and the screen unless
  /// `DevScopeConfig.capturesScreenshots` is off. Null when the capture
  /// failed (logged).
  static Future<DebugPanelSnapshot?> _snapshot(
    NavigatorState navigator,
    String routeLocation,
  ) async {
    if (!DebugKitRuntime.config.capturesScreenshots) {
      return DebugPanelSnapshot(
        capturedAt: DateTime.now(),
        routeLocation: routeLocation,
      );
    }
    final devicePixelRatio =
        MediaQuery.maybeDevicePixelRatioOf(navigator.context) ?? 1;
    isCapturing.value = true;
    try {
      // The frame without the bug button.
      await SchedulerBinding.instance.endOfFrame;
      final screenshot = await captureDebugAppScreenshot(
        devicePixelRatio: devicePixelRatio,
      );
      return DebugPanelSnapshot(
        capturedAt: DateTime.now(),
        routeLocation: routeLocation,
        screenshot: screenshot,
      );
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.warning(
        'Debug panel: the screen could not be captured',
        error,
        stackTrace,
      );
      return null;
    } finally {
      isCapturing.value = false;
    }
  }

  /// Clears [isUnlocking] and the open in progress; for `DevScope.reset`.
  static void reset() {
    isUnlocking.value = false;
    _isOpening = false;
  }
}
