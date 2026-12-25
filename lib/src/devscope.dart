import 'dart:async';

import 'package:devscope/src/app_version/debug_app_version.dart';
import 'package:devscope/src/bug_report/recording/debug_screen_recorder.dart';
import 'package:devscope/src/clock/debug_clock.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/crashes/debug_crash_reporter.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/crashes/debug_crashes_startup.dart';
import 'package:devscope/src/deep_links/debug_deep_link_log.dart';
import 'package:devscope/src/deep_links/debug_notification_log.dart';
import 'package:devscope/src/flags/debug_feature_flags.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/kit/debug_module_registry.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/logger/dev_logger.dart';
import 'package:devscope/src/mock/app/dev_mock_interceptor.dart';
import 'package:devscope/src/mock/app/dev_mocks.dart';
import 'package:devscope/src/modules/configured_debug_modules.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/network/capture/debug_network_capture_interceptor.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos_interceptor.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:devscope/src/panel/shake/debug_shake_opener.dart';
import 'package:devscope/src/performance/debug_performance_metrics.dart';
import 'package:devscope/src/performance/leaks/debug_closed_pages.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/qa/debug_qa_lock.dart';
import 'package:devscope/src/qa/debug_qa_policy.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/service/debug_service_extensions.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_recorder.dart';
import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// The entry point of the debug kit.
///
/// ```dart
/// void main() {
///   // Every build: the app reads its flags in release too.
///   DebugFeatureFlags.instance.register(appFeatureFlags);
///   // Debug builds only, so the panel and the app's own debug tools stay
///   // out of the release build.
///   if (DebugKit.isEnabled) {
///     DevScope.configure(
///       DevScopeConfig(talker: talker, featureFlags: appFeatureFlags, ...),
///     );
///   }
///   runApp(...);
/// }
/// ```
///
/// When [DebugKit.isEnabled] is false (always in release, where the kit's
/// code is dropped, but in an opt-in QA build: [DebugKit.isQaBuild]),
/// every call does nothing, but two: [configure] still
/// registers `config.featureFlags`, which the app reads in every build,
/// and sets `config.logger` (`DevLogger.configure`). Registering the flags
/// apart, as above, or calling `DevLogger.configure`, does the same.
abstract final class DevScope {
  /// The panel's tools, built from the configuration on first use.
  static DebugModuleRegistry get moduleRegistry => DebugPanelModules.registry;

  /// The configuration set by [configure], or the defaults.
  ///
  /// Read before [configure], it builds a default configuration with its
  /// own [talker], which [configure] then replaces. When the kit is off
  /// (always in release builds) its [talker] is switched off.
  static DevScopeConfig get config => DebugKitRuntime.config;

  /// The Talker the kit logs to. When the kit is off (always in release
  /// builds) it is a Talker that is switched off: it keeps no history and
  /// prints nothing.
  static Talker get talker => DebugKitRuntime.talker;

  /// Sets what the kit needs from the app and starts the frame timings.
  ///
  /// It calls `WidgetsFlutterBinding.ensureInitialized()`, so it can be
  /// called first in `main()`. An app with its own binding (for example
  /// Sentry's `SentryWidgetsFlutterBinding`) calls that binding's
  /// `ensureInitialized()` before [configure]: once Flutter's default
  /// binding exists, another cannot replace it, and the app's binding
  /// features (frame and ANR tracking) would be off.
  static void configure(DevScopeConfig config) {
    // The app reads its flags in every build: their defaults and remote
    // values must work in release too. Only overrides are debug-only.
    DebugFeatureFlags.instance.register(config.featureFlags);
    // The logger runs in every build too, with what the app opts in.
    final logger = config.logger;
    if (logger != null) DevLogger.configure(logger);
    if (!DebugKit.isEnabled) return;
    // Called first in `main()`, before `runApp`: the recorders below need
    // the scheduler and gesture bindings.
    WidgetsFlutterBinding.ensureInitialized();
    DebugKitRuntime.use(config);
    DevLogger.applyTalkerKeyColors();
    // A QA build with no valid expiry or no access gate stays inert: no
    // recorder starts and the panel does not open.
    final inertReason = DebugQaPolicy.inertReason(config);
    DebugQaPolicy.refuseAtConfigure(inertReason);
    if (inertReason != null) {
      DebugQaPolicy.warnOnce(inertReason, talker: config.talker);
      DebugShakeOpener.stop();
      DebugQaLock.stop();
      DebugPanelAttacher.removeBugButton();
      return;
    }
    final isQaBuild = DebugQaBuild.isQaBuild;
    if (isQaBuild) DebugQaPolicy.announce(config.talker);
    final qaAccess = config.qaAccess;
    if (qaAccess != null) {
      DebugQaLock.start(qaAccess, onLock: close);
    } else {
      DebugQaLock.stop();
    }
    DebugPanelModules.rebuildOnNextRead();
    DebugDarkModeLock.useThemeMode(
      read: config.readThemeMode,
      write: config.writeThemeMode,
    );
    // Added to the rules the app set before (`configureAppRules`, for
    // release logging), never in their place: a configuration without
    // `redaction:` keeps them.
    final redaction = config.redaction;
    SensitiveDataRedactor.mergeAppRules(
      extraSecretKeys: redaction.extraSecretKeys,
      extraPartialKeys: redaction.extraPartialKeys,
      phonePatterns: redaction.phonePatterns,
    );
    // A hidden tool's recorder does not run (its tile is not shown).
    if (DebugKitRuntime.isHidden(DebugBuiltInModuleIds.performance)) {
      DebugPerformanceMetrics.instance.stop();
    } else {
      DebugPerformanceMetrics.instance.start();
    }
    DebugTimelineRecorder.instance.stop();
    if (!DebugKitRuntime.isHidden(DebugBuiltInModuleIds.timeline)) {
      DebugTimelineRecorder.instance.start(talker: config.talker);
    }
    // Not in a QA build: a profile build keeps the VM service, and the
    // extensions would hand the kit's records to any debugger attached.
    if (!isQaBuild) registerDebugServiceExtensions();
    if (config.mocks case final mocks?) {
      unawaited(DevMocks.instance.configure(mocks));
    }
    // Reads the saved crashes even when they are not recorded, so the ones
    // past their 7 days are dropped.
    unawaited(startDebugCrashes(config));
    // A QA build opens on a shake only when its access allows it too.
    final opensOnShake =
        config.opensOnShake &&
        (!isQaBuild || (qaAccess?.opensOnShake ?? false));
    if (opensOnShake) {
      DebugShakeOpener.start();
    } else {
      DebugShakeOpener.stop();
    }
  }

  /// Opens the panel from the app (a hidden gesture, a menu item), behind
  /// the access gate (`DevScopeConfig.qaAccess`) when there is one.
  static Future<void> open() async {
    if (!DebugKit.isEnabled) return;
    await DebugPanelAttacher.openPanel();
  }

  /// Whether the panel is open: true from the moment it starts opening (a
  /// tap, a shake, [open]) until its home closes. Listen to it to close
  /// what the app put over the screen for the tester, such as the bug
  /// button's long-press menu.
  static ValueListenable<bool> get isOpen => DebugPanelState.isOpen;

  /// Closes the panel: its home and every screen opened above it, back to
  /// the app screen it was opened on. Does nothing when it is not open.
  ///
  /// For a quick action that takes the app somewhere (signs in, starts mock
  /// data): close the panel first, so the tester lands on the app.
  static void close() {
    if (!DebugKit.isEnabled || !DebugPanelState.isOpen.value) return;
    final navigator = DebugPanelAttacher.navigatorKey?.currentState;
    if (navigator != null) DebugPanelState.closeOn(navigator);
  }

  /// Records screen changes on the timeline, and the closed pages for the
  /// Performance tool's leak check: add it to the app's navigator
  /// (for go_router, `GoRouter(observers: [...])`). A plain observer when
  /// the kit is off.
  static NavigatorObserver navigatorObserver() => DebugKit.isEnabled
      ? DebugTimelineNavigatorObserver()
      : NavigatorObserver();

  /// Shows the bug button over [navigatorKey]'s navigator.
  static void attach(GlobalKey<NavigatorState> navigatorKey) {
    if (!DebugKit.isEnabled) return;
    DebugPanelAttacher.attach(navigatorKey);
  }

  /// Adds the kit's interceptors to [dio] in their places: capture first
  /// (before the app's own interceptors, so it sees every call), then
  /// chaos and mocks last (after them), in that order. Call it once the
  /// app's own interceptors are added, on every `Dio`.
  ///
  /// ```dart
  /// final dio = Dio()..interceptors.add(AuthInterceptor());
  /// DevScope.addDioInterceptors(dio);
  /// ```
  ///
  /// Calling it again adds nothing: an interceptor of the kit already on
  /// [dio] is kept. Does nothing when the kit is off (always in release
  /// builds). See [dioInterceptors] for what each one does.
  static void addDioInterceptors(Dio dio) {
    // Not an early return: the release compiler kept the interceptors that
    // came after one (tool/check_release_excludes_debug_kit.sh).
    if (DebugKit.isEnabled) _addDioInterceptors(dio);
  }

  static void _addDioInterceptors(Dio dio) {
    final interceptors = dio.interceptors;
    bool has<T>() => interceptors.any((interceptor) => interceptor is T);
    if (!has<DebugNetworkCaptureInterceptor>()) {
      interceptors.insert(0, DebugNetworkCaptureInterceptor());
    }
    if (!has<DebugNetworkChaosInterceptor>()) {
      interceptors.add(DebugNetworkChaosInterceptor());
    }
    if (!has<DevMockInterceptor>()) interceptors.add(DevMockInterceptor());
  }

  /// The interceptors to add to every `Dio` of the app: capture, chaos,
  /// then mocks, always these three (empty when the kit is off). Each
  /// passes requests straight on while its tool is hidden
  /// (`network-inspector`, `network-chaos`, `mocks`); the mocks one also
  /// until mocks are configured (`DevScopeConfig.mocks` or
  /// `DevMocks.instance.configure`, before or after this call) and switched
  /// on.
  ///
  /// [addDioInterceptors] places them. To place them yourself, put the
  /// first before the app's own interceptors and the others after them,
  /// in order:
  ///
  /// ```dart
  /// final debug = DevScope.dioInterceptors();
  /// dio.interceptors
  ///   ..insert(0, debug.first)
  ///   ..addAll(debug.skip(1));
  /// ```
  ///
  /// Mocks come after chaos, so chaos's faults win over a mock answer; see
  /// `DevMockInterceptor`.
  static List<Interceptor> dioInterceptors() => DebugKit.isEnabled
      ? [
          DebugNetworkCaptureInterceptor(),
          DebugNetworkChaosInterceptor(),
          DevMockInterceptor(),
        ]
      : const [];

  /// Deletes what the kit keeps on disk (the saved crashes, and the Mocks
  /// tool's kept choices), and the crashes and the recorded steps of a bug in
  /// memory too; for example when the user signs out, or a shared test device
  /// changes hands. Does nothing when the kit is off.
  static Future<void> clearPersistedData() async {
    if (!DebugKit.isEnabled) return;
    DebugScreenRecorder.instance.clear();
    await DebugCrashStore.instance.clearPersisted();
    await DevMocks.instance.clearPersistedSelection();
  }

  /// Back to the state before [configure], for tests: stops every
  /// recorder, removes the bug button, empties every store in memory (the
  /// crash file on disk is kept), drops the mocks (`DevMocks.instance`) and
  /// sets `DevLogger` back to its defaults.
  @visibleForTesting
  static void reset() {
    DebugShakeOpener.stop();
    DebugCrashReporter.instance.uninstall();
    DebugTimelineRecorder.instance.stop();
    DebugPerformanceMetrics.instance.stop();
    DebugPanelAttacher.reset();
    DebugPanelState.reset();
    DebugPanelSnapshot.reset();
    DebugScreenRecorder.instance.clear();
    DebugKitRuntime.reset();
    DebugPanelModules.rebuildOnNextRead();
    DebugCurrentRoute.reset();
    DebugDarkModeLock.reset();
    SensitiveDataRedactor.resetAppRules();
    DebugFeatureFlags.instance.reset();
    DebugNetworkLog.instance.reset();
    DebugNetworkChaos.instance.reset();
    DebugClock.instance.reset();
    DebugClosedPages.instance.clear();
    DebugWeakDevice.instance.reset();
    DebugAppVersion.instance.reset();
    DevMocks.instance.reset();
    DebugTimeline.instance.clear();
    DebugStateLog.instance.clear();
    DebugDeepLinkLog.instance.clear();
    DebugNotificationLog.instance.clear();
    DebugUiOverrides.instance.reset();
    DebugCrashStore.instance.forgetInMemory();
    DevLogger.reset();
    DebugQaLock.reset();
    DebugQaPolicy.reset();
    DebugPanelOpener.reset();
  }
}
