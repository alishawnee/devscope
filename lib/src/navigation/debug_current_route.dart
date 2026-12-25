import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

/// The app screen on top, as a masked route location, for tagging each
/// captured network call and crash with the screen that made it, read
/// through `DevScopeConfig.currentRouteLocation`. The debug panel's own
/// screens leave it on the app screen below them. Null until it is first
/// read.
abstract final class DebugCurrentRoute {
  static String? _location;

  /// The last app screen read.
  static String? get location => _location;

  /// Keeps [location] as the app screen now, unless it is null (the app
  /// gave no route): a known screen is never replaced by an unknown one.
  static void remember(String? location) {
    if (location != null) _location = location;
  }

  /// Reads the app screen now, keeps it as [location] and returns it: the
  /// screen to tag a new network call with. While the debug panel is open, the
  /// app screen below it (the panel's own routes are never the app's screen).
  static String? refreshForNewCall() {
    if (DebugPanelState.isOpen.value) return _location;
    remember(read());
    return _location;
  }

  /// The app's route location now, masked, read through
  /// `DevScopeConfig.currentRouteLocation`. Falls back to the last known
  /// [location] when the app gives no callback, or when the callback throws
  /// (a router read before it is mounted): reading the route must never
  /// break a request or the bug button.
  ///
  /// [reportsFailure] is off for a read on every frame: the first ones come
  /// before a router is ready, which is no fault of the callback.
  static String? read({bool reportsFailure = true}) {
    final readLocation = DebugKitRuntime.config.currentRouteLocation;
    if (readLocation == null) return _location;
    try {
      final location = readLocation();
      // Read on every frame too: masked again only when it changes.
      if (location == _lastRead?.location &&
          identical(DebugKitRuntime.config, _lastRead?.config)) {
        return _lastRead?.masked;
      }
      final masked = SensitiveDataRedactor.standard.redactText(location);
      _lastRead = (
        location: location,
        config: DebugKitRuntime.config,
        masked: masked,
      );
      return masked;
    } catch (error, stackTrace) {
      // The app's callback broke: keep the last known screen, and say so
      // once, so a stale route in reports can be explained.
      if (reportsFailure && !_hasReportedReadFailure) {
        _hasReportedReadFailure = true;
        DebugKitRuntime.talker.warning(
          'Debug kit: DevScopeConfig.currentRouteLocation failed; the '
          'last known route is used',
          error,
          stackTrace,
        );
      }
      return _location;
    }
  }

  static ({String location, DevScopeConfig config, String masked})? _lastRead;

  static bool _hasReportedReadFailure = false;

  /// Forgets [location]; for `DevScope.reset`.
  static void reset() {
    _location = null;
    _lastRead = null;
    _hasReportedReadFailure = false;
  }
}
