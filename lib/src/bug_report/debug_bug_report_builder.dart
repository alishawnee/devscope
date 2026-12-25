import 'dart:typed_data';

import 'package:devscope/src/app_info/debug_app_info_rows.dart';
import 'package:devscope/src/app_version/debug_app_version.dart';
import 'package:devscope/src/bug_report/debug_active_state_rows.dart';
import 'package:devscope/src/bug_report/debug_bug_report.dart';
import 'package:devscope/src/clock/debug_clock.dart';
import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/flags/debug_feature_flags.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// Puts a [DebugBugReport] together from what the kit recorded: the logs,
/// calls, crashes, timeline, state and the debug settings in use.
///
/// Each source is the kit's own unless given, so a test can give its own.
/// What only the screen knows (the description, the marked screenshot, the
/// device rows) is passed to [build].
class DebugBugReportBuilder {
  DebugBugReportBuilder({
    Talker? talker,
    DevScopeConfig? config,
    DebugNetworkLog? networkLog,
    DebugNetworkChaos? chaos,
    DebugUiOverrides? uiOverrides,
    DebugCrashStore? crashStore,
    DebugTimeline? timeline,
    DebugStateLog? stateLog,
    DebugFeatureFlags? featureFlags,
    DebugClock? appClock,
    this._clock = DateTime.now,
  }) : _talker = talker ?? DebugKitRuntime.talker,
       _config = config ?? DebugKitRuntime.config,
       _networkLog = networkLog ?? DebugNetworkLog.instance,
       _chaos = chaos ?? DebugNetworkChaos.instance,
       _uiOverrides = uiOverrides ?? DebugUiOverrides.instance,
       _crashStore = crashStore ?? DebugCrashStore.instance,
       _timeline = timeline ?? DebugTimeline.instance,
       _stateLog = stateLog ?? DebugStateLog.instance,
       _featureFlags = featureFlags ?? DebugFeatureFlags.instance,
       _appClock = appClock ?? DebugClock.instance;

  /// The crashes a report carries, newest first.
  static const int maxCrashes = 5;

  final Talker _talker;
  final DevScopeConfig _config;
  final DebugNetworkLog _networkLog;

  /// Where the report's log lines come from; the bug report screen logs
  /// its own failures there too.
  Talker get talker => _talker;

  /// Where the report's calls come from.
  DebugNetworkLog get networkLog => _networkLog;
  final DebugNetworkChaos _chaos;
  final DebugUiOverrides _uiOverrides;
  final DebugCrashStore _crashStore;

  /// Whether the report carries crashes (`crashes.txt`).
  bool get hasCrashes => _crashStore.crashes.isNotEmpty;

  final DebugTimeline _timeline;

  /// Whether the report carries the timeline (`timeline.txt`).
  bool get hasTimeline => _timeline.events.isNotEmpty;

  final DebugStateLog _stateLog;

  /// Whether the report carries the names of the app's state (`state.txt`).
  bool get hasState => _stateLog.entries.isNotEmpty;

  final DebugFeatureFlags _featureFlags;
  final DebugClock _appClock;
  final DateTime Function() _clock;

  DebugBugReport build({
    required String description,
    required String routeLocation,
    required Map<String, String> deviceRows,
    PackageInfo? packageInfo,
    Uint8List? screenshotPng,
    Uint8List? recordingGif,
  }) {
    final environment =
        debugReadEnvironment(_config) ?? debugUnknownEnvironment;
    return DebugBugReport(
      description: description,
      createdAt: _clock(),
      routeLocation: routeLocation,
      deviceRows: deviceRows,
      appRows: debugAppInfoRows(
        packageInfo: packageInfo,
        environment: environment,
        dartVersion: DebugPlatform.dartVersion,
      ),
      logLines: [
        for (final logData in _talker.history) logData.generateTextMessage(),
      ],
      networkCalls: _networkLog.calls,
      screenshotPng: screenshotPng,
      recordingGif: recordingGif,
      crashTexts: [
        for (final crash in _crashStore.crashes.take(maxCrashes))
          crash.toText(),
      ],
      timelineLines: [for (final event in _timeline.events) event.toLine()],
      providerStateLines: [
        for (final entry in _stateLog.entries)
          // Names and statuses only: a value can hold personal data the
          // redactor does not recognise (a name), so values stay on the
          // device, in the State tool.
          '${entry.label}: ${entry.status.label}, ${entry.updateCount} '
              'changes',
      ],
      debugStateRows: debugActiveStateRows(
        featureFlagOverrides: _featureFlags.overrideRows(),
        appRows: debugReadActiveStateRows(_config),
        switchedEnvironment: environment.isSwitched ? environment.name : null,
        chaosSettings: _chaos.settings,
        uiOverrides: _uiOverrides,
        // Hidden, the app reads the real time however the clock was moved.
        clockOffset: DebugKitRuntime.isHidden(DebugBuiltInModuleIds.clock)
            ? Duration.zero
            : _appClock.offset,
        pretendedVersion:
            DebugKitRuntime.isHidden(DebugBuiltInModuleIds.appVersion)
            ? null
            : DebugAppVersion.instance.pretended,
        slowdown: DebugWeakDevice.instance.slowdown,
        hasLittleImageMemory: DebugWeakDevice.instance.hasLittleImageMemory,
      ),
    );
  }
}
