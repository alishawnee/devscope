import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/crashes/debug_crash_reporter.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/platform/debug_platform.dart';

/// Starts recording crashes for [config]; `DevScope.configure` calls it.
///
/// The crash handlers are installed only when crashes are recorded
/// ([DebugKitRuntime.recordsCrashes]), but the saved crashes are read in
/// every case: reading drops those past [DebugCrashStore.maxAge], so a file
/// left by an earlier run does not stay forever once crashes are turned off
/// or hidden. Under `flutter test` ([isRunningTests] by default) the test
/// framework owns the error handlers, and nothing is installed nor read.
///
/// Completes when the saved crashes are read (and the old ones dropped).
Future<void> startDebugCrashes(
  DevScopeConfig config, {
  DebugCrashReporter? reporter,
  DebugCrashStore? store,
  bool? isRunningTests,
}) {
  final crashReporter = reporter ?? DebugCrashReporter.instance;
  crashReporter.uninstall();
  if (isRunningTests ?? DebugPlatform.isRunningTests) return Future.value();
  if (DebugKitRuntime.recordsCrashes(config)) crashReporter.install();
  return (store ?? DebugCrashStore.instance).load();
}
