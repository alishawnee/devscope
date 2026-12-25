import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/qa/debug_qa_policy.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:talker_flutter/talker_flutter.dart';

/// The configuration the kit runs with, set by `DevScope.configure`.
///
/// It sits below every tool, so a screen or a recorder reads the
/// configuration from here, not through `DevScope`, which builds the tools
/// and so must stay above them.
abstract final class DebugKitRuntime {
  static DevScopeConfig? _config;

  /// The defaults, built once on first use; never replaced.
  static final DevScopeConfig _defaults = _buildDefaults();

  static bool _hasBuiltDefaults = false;

  /// Whether the defaults (and their own `Talker`) were built; for tests.
  @visibleForTesting
  static bool get hasBuiltDefaults => _hasBuiltDefaults;

  static DevScopeConfig _buildDefaults() {
    _hasBuiltDefaults = true;
    return DevScopeConfig();
  }

  /// The configuration when the kit is off: its Talker is switched off, so
  /// a call the app forgot to guard keeps nothing and prints nothing.
  static final DevScopeConfig _disabled = DevScopeConfig(
    talker: Talker(
      settings: TalkerSettings(
        enabled: false,
        useConsoleLogs: false,
        useHistory: false,
      ),
    ),
  );

  /// Set to false to run as if [DebugKit.isEnabled] were false; for tests.
  /// It can only turn the kit off, never on.
  @visibleForTesting
  static bool? isEnabledOverride;

  static bool get _isEnabled =>
      DebugKit.isEnabled &&
      (isEnabledOverride ?? true) &&
      DebugQaPolicy.allowsKit;

  /// Whether the kit runs: [DebugKit.isEnabled], unless a test turned it
  /// off with [isEnabledOverride], or a QA build is inert (its expiry
  /// passed, or `DevScope.configure` found no access gate).
  static bool get isEnabled => _isEnabled;

  /// Whether the kit runs as a QA build ([DebugKit.isQaBuild], or a test's
  /// `DebugQaBuild.isQaBuildOverride`).
  static bool get isQaBuild => DebugQaBuild.isQaBuild;

  /// The Talker given to `DevScope.configure`, even when the kit is
  /// inert; null before it. For the one warning an inert QA build logs.
  static Talker? get configuredTalker => _config?.talker;

  /// The configuration given to `DevScope.configure`, or [_defaults]
  /// before it (and after a reset).
  ///
  /// The defaults are never cached as the configuration: `configure` is
  /// what sets it. What is logged before `configure` goes to the defaults'
  /// own `Talker`, not the app's. When the kit is off (always in release
  /// builds) it is a configuration whose `Talker` is switched off, and the
  /// defaults are never built.
  static DevScopeConfig get config {
    if (!_isEnabled) return _disabled;
    return _config ?? _defaults;
  }

  static Talker get talker => config.talker;

  /// Whether the built-in tool [moduleId] is hidden
  /// (`DevScopeConfig.hiddenModuleIds`): its recorder then does not run.
  ///
  /// Before `configure` (and when the kit is off) nothing is hidden: the
  /// defaults hide nothing, so they are not built just to be asked.
  static bool isHidden(String moduleId) =>
      _isEnabled && (_config?.hiddenModuleIds.contains(moduleId) ?? false);

  /// Whether the crash recorder runs with [config]: crashes are recorded
  /// and the Crashes tool is not hidden.
  static bool recordsCrashes(DevScopeConfig config) =>
      config.recordsCrashes &&
      !config.hiddenModuleIds.contains(DebugBuiltInModuleIds.crashes);

  /// Called by `DevScope.configure`.
  static void use(DevScopeConfig config) => _config = config;

  /// Drops the configuration; for `DevScope.reset`.
  static void reset() => _config = null;
}

/// The ids of the built-in tools whose recorders run only while the tool
/// is shown (not in `DevScopeConfig.hiddenModuleIds`).
abstract final class DebugBuiltInModuleIds {
  static const String timeline = 'timeline';
  static const String performance = 'performance';
  static const String crashes = 'crashes';
  static const String networkInspector = 'network-inspector';
  static const String networkChaos = 'network-chaos';

  /// The State tool: hidden, `DebugStateLog`, `DebugStateWatch.watch` and
  /// `DebugStateTracking` record nothing.
  static const String state = 'state';

  /// The Clock tool: hidden, `DebugClock.now` is the real time.
  static const String clock = 'clock';

  /// The App version tool: hidden, `DebugAppVersion.of` gives the installed
  /// version.
  static const String appVersion = 'app-version';

  /// The Deep links tool: hidden, `DebugNotificationLog` records nothing.
  static const String deepLinks = 'deep-links';

  /// The Mocks tool: hidden, no request is mocked.
  static const String mocks = 'mocks';
}
