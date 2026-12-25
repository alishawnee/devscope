import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/kit/debug_module.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' show ThemeMode;

/// The environment [config] names now, or null when the app's callback
/// threw (such as before its services are ready): a broken callback must
/// break neither the panel nor a bug report. Logged once per configuration.
DebugKitEnvironmentInfo? debugReadEnvironment(DevScopeConfig config) =>
    _readOrNull(config, 'environment', config.environment);

/// Shown when the app could not name its environment.
const DebugKitEnvironmentInfo debugUnknownEnvironment = DebugKitEnvironmentInfo(
  name: 'unknown (see Logs)',
);

/// The app's own rows of a bug report; one row that says so when its
/// callback threw.
Map<String, String> debugReadActiveStateRows(DevScopeConfig config) {
  final read = config.activeStateRows;
  if (read == null) return const {};
  return _readOrNull(config, 'activeStateRows', read) ??
      const {'App state': 'the app could not give it (see Logs)'};
}

/// The app's theme mode, or null without a reader or when it threw.
ThemeMode? debugReadThemeMode(DevScopeConfig config) {
  final read = config.readThemeMode;
  return read == null ? null : _readOrNull(config, 'readThemeMode', read);
}

/// What [read] gives of [module]'s [member], or [fallback] when it threw: a
/// broken tool of the app must not take the whole panel with it. Logged once
/// per configuration.
T debugReadModule<T>(
  DebugModule module,
  String member, {
  required T Function() read,
  required T fallback,
}) {
  try {
    return read();
  } catch (error, stackTrace) {
    debugReportFailedCallback(
      DebugKitRuntime.config,
      'extraModules (${module.id}, $member)',
      error,
      stackTrace,
    );
    return fallback;
  }
}

/// The callbacks reported already, by configuration.
final Expando<Set<String>> _reported = Expando('failed app callbacks');

T? _readOrNull<T extends Object>(
  DevScopeConfig config,
  String name,
  T Function() read,
) {
  try {
    return read();
  } catch (error, stackTrace) {
    debugReportFailedCallback(config, name, error, stackTrace);
    return null;
  }
}

/// Logs that the app's callback [name] of [config] threw; once for each
/// configuration, however often it is read.
void debugReportFailedCallback(
  DevScopeConfig config,
  String name,
  Object error,
  StackTrace stackTrace,
) {
  if (!(_reported[config] ??= {}).add(name)) return;
  config.talker.warning(
    'Debug kit: DevScopeConfig.$name failed',
    error,
    stackTrace,
  );
}
