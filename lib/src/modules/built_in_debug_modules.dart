import 'package:devscope/src/app_info/debug_app_info_module.dart';
import 'package:devscope/src/app_version/debug_app_version_module.dart';
import 'package:devscope/src/bug_report/debug_bug_report_module.dart';
import 'package:devscope/src/clock/debug_clock_module.dart';
import 'package:devscope/src/crashes/debug_crashes_module.dart';
import 'package:devscope/src/current_user/debug_current_user_module.dart';
import 'package:devscope/src/deep_links/debug_deep_links_module.dart';
import 'package:devscope/src/device/debug_device_module.dart';
import 'package:devscope/src/environment/debug_environment_module.dart';
import 'package:devscope/src/errors/debug_errors_module.dart';
import 'package:devscope/src/flags/debug_feature_flags_module.dart';
import 'package:devscope/src/fresh_start/debug_fresh_start_module.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/logs/debug_logs_module.dart';
import 'package:devscope/src/mock/app/debug_mocks_module.dart';
import 'package:devscope/src/navigation/debug_navigation_module.dart';
import 'package:devscope/src/network/debug_network_chaos_module.dart';
import 'package:devscope/src/network/debug_network_inspector_module.dart';
import 'package:devscope/src/performance/debug_performance_module.dart';
import 'package:devscope/src/state/debug_state_module.dart';
import 'package:devscope/src/storage/debug_storage_module.dart';
import 'package:devscope/src/timeline/debug_timeline_module.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides_module.dart';

/// The modules the debug panel ships with, in tile order within each
/// [DebugModuleGroup].
List<DebugModule> builtInDebugModules() => const [
  DebugLogsModule(),
  DebugNetworkInspectorModule(),
  DebugErrorsModule(),
  DebugCrashesModule(),
  DebugTimelineModule(),
  DebugStateModule(),
  DebugStorageModule(),
  DebugCurrentUserModule(),
  DebugPerformanceModule(),
  DebugDeviceModule(),
  DebugAppInfoModule(),
  DebugBugReportModule(),
  DebugEnvironmentModule(),
  DebugNetworkChaosModule(),
  DebugMocksModule(),
  DebugClockModule(),
  DebugAppVersionModule(),
  DebugFeatureFlagsModule(),
  DebugUiOverridesModule(),
  DebugFreshStartModule(),
  DebugNavigationModule(),
  DebugDeepLinksModule(),
];
