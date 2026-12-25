import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:flutter/widgets.dart';

/// Whether the debug panel is open, and how its routes are named.
///
/// The panel's screens write it; the recorders read it to leave the panel's
/// own taps, screens and routes out of what they record, without depending
/// on the panel's widgets.
abstract final class DebugPanelState {
  /// True while the panel's home is on screen, or being pushed.
  static final ValueNotifier<bool> isOpen = ValueNotifier<bool>(false);

  /// Homes mounted now; more than one only if one was pushed some other way.
  static int _mountedHomeCount = 0;

  /// True from [markOpening] until a home mounts or its route ends.
  static bool _isOpening = false;

  static void _update() {
    final wasOpen = isOpen.value;
    isOpen.value = _isOpening || _mountedHomeCount > 0;
    // The screenshot was for this opening's bug report: free it on close.
    if (wasOpen && !isOpen.value) DebugPanelSnapshot.releaseScreenshot();
  }

  /// The home is being pushed: [isOpen] turns true at once, before the route
  /// builds, so a second tap or a shake in the same frame does not push a
  /// second home.
  static void markOpening() {
    _isOpening = true;
    _update();
  }

  /// The push ended without a home (or the home's route completed).
  static void markOpeningEnded() {
    _isOpening = false;
    _update();
  }

  /// A home mounted. Listeners are told after the frame: they rebuild, which
  /// they may not do while the home's route builds.
  static void markHomeMounted() {
    _mountedHomeCount++;
    _isOpening = false;
    _updateAfterFrame();
  }

  /// A home was disposed.
  static void markHomeUnmounted() {
    _mountedHomeCount--;
    _updateAfterFrame();
  }

  static void _updateAfterFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _update());

  /// Pops the panel's home and every page above it off [navigator], back to
  /// the app screen it was opened on.
  static void closeOn(NavigatorState navigator) {
    var isHomeClosed = false;
    navigator.popUntil((route) {
      if (isHomeClosed || route.isFirst) return true;
      // Pops the home itself, then stops below it.
      if (route.settings.name == homeRouteName) isHomeClosed = true;
      return false;
    });
  }

  /// Back to closed, with no home counted; for `DevScope.reset`.
  static void reset() {
    _mountedHomeCount = 0;
    _isOpening = false;
    isOpen.value = false;
  }

  /// The route name of the panel's home.
  static const String homeRouteName = 'debug-kit-home';

  static const String _moduleRoutePrefix = 'debug-module/';

  /// The route name of the tool with [moduleId].
  static String moduleRouteName(String moduleId) =>
      '$_moduleRoutePrefix$moduleId';

  /// Whether [routeName] is one of the panel's own routes.
  static bool isPanelRoute(String routeName) =>
      routeName == homeRouteName || routeName.startsWith(_moduleRoutePrefix);
}

/// A widget the panel puts over the app (the bug button). A tap on it is the
/// tester's, not the app's, so the timeline leaves it out.
abstract interface class DebugPanelOverlayWidget {}
