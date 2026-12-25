import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:flutter/foundation.dart';

/// Where a flag's current value comes from.
enum DebugFeatureFlagSource {
  /// Set by a tester in the debug panel (debug builds only).
  override,

  /// From the app's remote config.
  remote,

  /// The flag's default.
  defaultValue;

  String get label => switch (this) {
    override => 'Override',
    remote => 'Remote',
    defaultValue => 'Default',
  };
}

/// An on/off switch of the app, shown in the Feature flags tool.
@immutable
class DebugFeatureFlag {
  const DebugFeatureFlag({
    required this.key,
    required this.title,
    required this.defaultValue,
    this.description,
    this.readRemoteValue,
  });

  /// Stable and unique (`checkout.new_flow`).
  final String key;
  final String title;
  final String? description;
  final bool defaultValue;

  /// The remote config's value, or null when it has none. When it throws
  /// (the remote config is not ready), the flag has its default.
  final bool? Function()? readRemoteValue;
}

/// The app's feature flags and the tester's overrides.
///
/// A flag resolves to the override first (debug builds only), then the
/// remote value, then its default. Flags given to `DevScope.configure`
/// are registered in every build, release included, so the app can read
/// them through this class in production. Overrides are kept in
/// memory until the app is closed; a restart in place (`DebugAppRestart`)
/// keeps them.
///
/// ```dart
/// final isNewCheckoutOn = DebugFeatureFlags.instance.isEnabled('checkout.new_flow');
/// ```
class DebugFeatureFlags extends ChangeNotifier {
  static final DebugFeatureFlags instance = DebugFeatureFlags();

  final Map<String, DebugFeatureFlag> _flags = {};
  final Map<String, bool> _overrides = {};

  List<DebugFeatureFlag> get flags => List.unmodifiable(_flags.values);

  bool get hasOverrides => _overrides.isNotEmpty;

  /// Adds [flags]; a key already registered is replaced.
  void register(Iterable<DebugFeatureFlag> flags) {
    for (final flag in flags) {
      _flags[flag.key] = flag;
    }
    notifyListeners();
  }

  /// The flag's value; false for a key that was never registered.
  bool isEnabled(String key) => resolve(key).value;

  /// The flag's value and where it came from.
  ({bool value, DebugFeatureFlagSource source}) resolve(String key) {
    final override = _overrides[key];
    if (DebugKit.isEnabled && override != null) {
      return (value: override, source: DebugFeatureFlagSource.override);
    }
    final flag = _flags[key];
    if (flag == null) {
      return (value: false, source: DebugFeatureFlagSource.defaultValue);
    }
    final remoteValue = _remoteValueOf(flag);
    if (remoteValue != null) {
      return (value: remoteValue, source: DebugFeatureFlagSource.remote);
    }
    return (
      value: flag.defaultValue,
      source: DebugFeatureFlagSource.defaultValue,
    );
  }

  static bool? _remoteValueOf(DebugFeatureFlag flag) {
    try {
      return flag.readRemoteValue?.call();
    } catch (error, stackTrace) {
      if (DebugKit.isEnabled) {
        debugReportFailedCallback(
          DebugKitRuntime.config,
          'featureFlags (${flag.key}, readRemoteValue)',
          error,
          stackTrace,
        );
      }
      return null;
    }
  }

  /// Forces the flag with [key] to [value] (debug builds only; nothing
  /// when the kit is off). Throws an [ArgumentError] for a key that was
  /// never registered, so a mistyped key does not go unnoticed.
  void setOverride(String key, bool value) {
    if (!DebugKit.isEnabled) return;
    if (!_flags.containsKey(key)) {
      throw ArgumentError.value(key, 'key', 'is not a registered flag');
    }
    _overrides[key] = value;
    notifyListeners();
  }

  /// Drops the override of [key], if any. Works whether or not the kit is
  /// on: with the kit off there is no override to drop.
  void clearOverride(String key) {
    if (_overrides.remove(key) != null) notifyListeners();
  }

  /// Drops every override; works whether or not the kit is on, like
  /// [clearOverride].
  void clearOverrides() {
    if (_overrides.isEmpty) return;
    _overrides.clear();
    notifyListeners();
  }

  /// `key: value` for each overridden flag, for bug reports.
  Map<String, String> overrideRows() => {
    for (final entry in _overrides.entries) entry.key: '${entry.value}',
  };

  /// Forgets every flag and override; for `DevScope.reset`.
  void reset() {
    _flags.clear();
    _overrides.clear();
    notifyListeners();
  }
}
