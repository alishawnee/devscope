import 'package:devscope/devscope.dart';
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
import 'package:devscope/src/logs/debug_logs_module.dart';
import 'package:devscope/src/mock/app/debug_mocks_module.dart';
import 'package:devscope/src/modules/built_in_debug_modules.dart';
import 'package:devscope/src/navigation/debug_navigation_module.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/debug_network_chaos_module.dart';
import 'package:devscope/src/network/debug_network_inspector_module.dart';
import 'package:devscope/src/performance/debug_performance_module.dart';
import 'package:devscope/src/state/debug_state_module.dart';
import 'package:devscope/src/storage/debug_storage_module.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/timeline/debug_timeline_module.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides_module.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(
    () => DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
      ),
    ),
  );
  tearDown(DevScope.reset);

  group('the built-in tools', () {
    test('should list each tool once, in order, with a title', () {
      // Arrange
      const tools = <DebugModule>[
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

      // Act
      final ids = [for (final module in builtInDebugModules()) module.id];

      // Assert
      expect(ids, [for (final tool in tools) tool.id]);
      expect(ids.toSet(), hasLength(ids.length));
      expect(tools.every((tool) => tool.title.isNotEmpty), isTrue);
    });
  });

  group('the tool badges show what the tools hold', () {
    test('should count the calls and the timeline steps', () {
      // Arrange
      DebugNetworkRecorder.instance.start(
        method: 'GET',
        url: Uri.parse('https://api.example.com/v1/a'),
      );
      DebugTimeline.instance.record(DebugTimelineEventKind.tap, 'Pay');

      // Act
      final callsLabel = const DebugNetworkInspectorModule().statusLabel;
      final stepsLabel = const DebugTimelineModule().statusLabel;

      // Assert
      expect(callsLabel, '${DebugNetworkLog.instance.calls.length}');
      expect(stepsLabel, '${DebugTimeline.instance.events.length}');
    });

    test('should say On only while chaos or a UI override is on', () {
      // Arrange
      final chaosLabelOff = const DebugNetworkChaosModule().statusLabel;
      final overridesLabelOff = const DebugUiOverridesModule().statusLabel;

      // Act
      DebugNetworkChaos.instance.setGlobalFault(DebugNetworkFault.offline);
      DebugUiOverrides.instance.setGridShown(true);

      // Assert
      expect(chaosLabelOff, isNull);
      expect(overridesLabelOff, isNull);
      expect(const DebugNetworkChaosModule().statusLabel, 'On');
      expect(const DebugUiOverridesModule().statusLabel, 'On');
    });

    test('should count the flag overrides and show flags only when any', () {
      // Arrange
      const module = DebugFeatureFlagsModule();
      final isAvailableWithoutFlags = module.isAvailable;
      DebugFeatureFlags.instance.register(const [
        DebugFeatureFlag(
          key: 'new-home',
          title: 'New home',
          defaultValue: false,
        ),
      ]);

      // Act
      DebugFeatureFlags.instance.setOverride('new-home', true);

      // Assert
      expect(isAvailableWithoutFlags, isFalse);
      expect(module.isAvailable, isTrue);
      expect(module.statusLabel, '1');
    });

    test('should show navigation only when the app gives a route stack', () {
      // Arrange
      const module = DebugNavigationModule();

      // Act
      final isAvailable = module.isAvailable;

      // Assert
      expect(isAvailable, isFalse);
    });

    test('should count the state errors and show no new crash', () {
      // Arrange
      DebugStateLog.instance.recordError(
        Object(),
        label: 'cart',
        error: StateError('failed'),
      );

      // Act
      final stateLabel = const DebugStateModule().statusLabel;
      final crashesLabel = const DebugCrashesModule().statusLabel;

      // Assert
      expect(stateLabel, isNotNull);
      expect(crashesLabel, isNull);
    });
  });
}
