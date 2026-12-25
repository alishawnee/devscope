import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter/foundation.dart';

/// The version the app takes itself for, which the App version tool can
/// change: with an old one, the app's own check finds an update on the real
/// server and shows its "update the app" screen, without a change on the
/// server or an old build.
///
/// Hand the installed version over with [DebugAppVersion.of] where the app
/// compares it, and set `DevScopeConfig.usesDebugAppVersion` to show the
/// tool.
///
/// Held in memory, so closing the app goes back to the installed version. It
/// notifies its listeners when it changes.
class DebugAppVersion extends ChangeNotifier {
  /// One of its own, for a test or a screen given its own; the app reads
  /// [of].
  DebugAppVersion();

  /// The one [of] reads.
  static final DebugAppVersion instance = DebugAppVersion();

  /// The version to compare: the one chosen in the tool, else [installed]
  /// (`packageInfo.version`, or the build number for an app that compares
  /// that). A release build always gets [installed], and so does an app that
  /// hides the tool (`DevScopeConfig.hiddenModuleIds`).
  static String of(String installed) {
    if (!DebugKit.isEnabled) return installed;
    if (!DebugKitRuntime.isEnabled ||
        DebugKitRuntime.isHidden(DebugBuiltInModuleIds.appVersion)) {
      return installed;
    }
    return instance.read(installed);
  }

  String? _installed;
  String? _pretended;

  /// The version the app handed over last; null when it has not yet.
  String? get installed => _installed;

  /// The version the app gets instead of its own; null when it gets its own.
  String? get pretended => _pretended;

  /// What [of] does, for this one.
  String read(String installed) {
    _installed = installed;
    return _pretended ?? installed;
  }

  /// Makes the app take itself for [version].
  void pretend(String version) => _setPretended(version);

  /// Back to the installed version.
  void reset() => _setPretended(null);

  void _setPretended(String? version) {
    if (!DebugKit.isEnabled || version == _pretended) return;
    _pretended = version;
    DebugTimeline.instance.record(
      DebugTimelineEventKind.lifecycle,
      version == null
          ? 'App version back to the installed one'
          : 'App version shown to the app: $version',
    );
    notifyListeners();
  }
}

/// Whether [text] can be a version: `1.0.0`, `412`, `2.3.0-dev+12`.
bool debugIsVersion(String text) => RegExp(r'^\d[\w.+-]*$').hasMatch(text);

/// The versions worth trying next to [installed], by what they test: one
/// older than any the server still accepts, the one just before, and one
/// newer than the store's. Empty when [installed] starts with no number.
Map<String, String> debugVersionChoices(String installed) {
  final numbers = RegExp(r'^\d+(\.\d+)*').stringMatch(installed);
  if (numbers == null) return const {};
  final parts = [
    for (final part in numbers.split('.')) int.tryParse(part) ?? 0,
  ];
  final zeros = List.filled(parts.length, 0);
  final lastUsed = parts.lastIndexWhere((part) => part > 0);
  final choices = {
    'Very old': ([...zeros]..last = 1).join('.'),
    if (lastUsed >= 0) 'One before': ([...parts]..[lastUsed] -= 1).join('.'),
    'Newer': ([...zeros]..first = parts.first + 1).join('.'),
  };
  // Each version once: before 0.0.2, "very old" is "one before" too.
  final offered = {numbers};
  return {
    for (final MapEntry(:key, :value) in choices.entries)
      if (offered.add(value)) key: value,
  };
}
