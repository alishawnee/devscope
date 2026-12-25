/// An in-app debug panel for Flutter apps, compiled out of release builds.
///
/// This library is the API of README.md: setting the kit up, recording
/// calls and state, feature flags, masking, restarting the app, and what an
/// app's own tool needs to look like the panel. Also exported for apps that
/// wire the kit by hand:
///
/// - [DebugHomeScreen], to open the panel from the app's own route;
/// - the Dio capture, chaos and mock interceptors, for an app that must
///   place them apart around its own interceptors (otherwise use
///   `DevScope.dioInterceptors()`);
/// - [DebugNetworkChaos] and its rule and fault types, to script chaos from
///   an app tool;
/// - [DebugChoiceChips] and [DebugConfirmSheet], for app tools.
///
/// The kit's other screens, recorders and stores are internal.
///
/// Names follow one rule:
///
/// - `DevScope` is the entry point, and `DevScopeConfig` its settings
///   (`DevScopeQaAccess` the access gate of a QA build);
/// - `DevLogger` is the logger, which also runs in release builds when the
///   app opts in, and `DevLoggerConfig` its settings; `DevLog*` are its value
///   types (`DevLogLevel`, `DevLogRecord`, `DevLogSink`) and `Dev*Sink` its
///   built-in outputs (`DevConsoleSink`, `DevPanelSink`, `DevCallbackSink`).
///   `package:devscope/dev_logger.dart` exports them alone;
/// - `DebugKit` is the release-build switch ([DebugKit.isEnabled], and
///   [DebugKit.isQaBuild] for internal QA builds), and
///   `DebugKit*` the value types and callbacks of `DevScopeConfig`
///   (`DebugKitQuickAction`, `DebugKitRedactionRules`…); inside the kit,
///   `DebugKitRuntime` holds that configuration;
/// - `DebugPanel*` is the panel itself (opening it, its state);
/// - `Debug*` is every tool and recorder (`DebugFeatureFlags`,
///   `DebugStateLog`, `DebugNetworkChaos`…);
/// - `DevMocks` is the mocks in the app (its controller, debug builds
///   only), and `DevMock*` the rest of the mocks: the app side
///   (`DevMockConfig`, `DevMockSource`, `DevMockTransform`,
///   `DevMockInterceptor`) and the core (`DevMockSet`, `DevMockEngine`,
///   `DevMockRequest`, `DevMockResult`…). This library exports the app side
///   and the core types an app's config and transforms use;
///   `package:devscope/dev_mocks.dart` exports the pure-Dart core
///   (models, set, engine, parser, privacy check), for example to read
///   the endpoints of `DevMocks.instance.mockSet`;
/// - `Dk*` is the panel's look, its primitives (`DkColors`, `DkText`,
///   `DkButton`…); `Debug*` widgets built from them for one job
///   ([DebugChoiceChips], [DebugConfirmSheet]) are made for app tools too.
///
/// `SensitiveDataRedactor` is the one exception, named for what it does.
///
/// Versioning: until 1.0, a minor release (0.x.0) may change this API and
/// a patch release does not. Enums ([DebugNetworkFault], [DevMockFault],
/// [DevMockUnmatchedKind], [DebugModuleGroup], [DevLogLevel]…) may gain
/// values in a minor release: give a `switch` over them a default case.
/// The Talker and `Permission` types are re-exported as their own
/// packages define them, and follow those packages' versions.
library;

// A `DevScopeConfig.permissions` value, so an app need not depend on
// permission_handler itself.
export 'package:permission_handler/permission_handler.dart' show Permission;

// The logger the kit reads (`DevScopeConfig.talker`, `DevScope.talker`),
// so an app builds its own Talker, logs to it and observes its routes
// without depending on talker_flutter itself. Only the types those need;
// they follow talker_flutter's own versions.
export 'package:talker_flutter/talker_flutter.dart'
    show LogLevel, Talker, TalkerLog, TalkerRouteObserver, TalkerSettings;

export 'src/app_version/debug_app_version.dart' show DebugAppVersion;
export 'src/clock/debug_clock.dart' show DebugClock;
export 'src/config/devscope_config.dart';
export 'src/deep_links/debug_notification_log.dart';
export 'src/deep_links/debug_test_notification.dart' show DebugTestNotification;
export 'src/devscope.dart';
export 'src/flags/debug_feature_flags.dart';
export 'src/home/debug_home_screen.dart' show DebugHomeScreen;
export 'src/kit/debug_kit.dart';
export 'src/kit/debug_module.dart';
export 'src/kit/debug_module_registry.dart' show DebugModuleRegistry;
export 'src/logger/dev_console_sink.dart';
export 'src/logger/dev_http_log_tags.dart';
export 'src/logger/dev_log_colors.dart';
export 'src/logger/dev_log_level.dart';
export 'src/logger/dev_log_record.dart';
export 'src/logger/dev_log_sink.dart';
export 'src/logger/dev_logger.dart';
export 'src/logger/dev_logger_config.dart';
export 'src/logger/dev_panel_sink.dart';
export 'src/mock/app/dev_mock_config.dart';
export 'src/mock/app/dev_mock_interceptor.dart';
export 'src/mock/app/dev_mock_source.dart';
export 'src/mock/app/dev_mock_transform.dart';
export 'src/mock/app/dev_mocks.dart';
export 'src/mock/core/dev_mock_issue.dart';
export 'src/mock/core/dev_mock_manifest.dart'
    show DevMockUnmatched, DevMockUnmatchedKind;
export 'src/mock/core/dev_mock_request.dart' hide devMockSingleOrList;
export 'src/mock/core/dev_mock_response.dart' show DevMockFault;
export 'src/mock/core/dev_mock_result.dart';
export 'src/mock/core/dev_mock_scenario.dart';
export 'src/mock/core/dev_mock_set.dart';
export 'src/network/capture/debug_network_capture_interceptor.dart';
export 'src/network/capture/debug_network_recorder.dart';
export 'src/network/chaos/debug_endpoint_rule.dart';
export 'src/network/chaos/debug_network_chaos.dart';
export 'src/network/chaos/debug_network_chaos_interceptor.dart';
export 'src/network/chaos/debug_network_chaos_settings.dart';
export 'src/network/chaos/debug_network_fault.dart';
export 'src/network/chaos/debug_network_preset.dart';
export 'src/qa/devscope_qa_access.dart';
export 'src/redaction/sensitive_data_redactor.dart';
export 'src/restart/debug_app_restart.dart';
export 'src/restart/debug_app_restart_scope.dart';
export 'src/service/debug_service_extensions.dart'
    show debugServiceExtensionNames;
export 'src/state/debug_state_log.dart';
export 'src/state/debug_state_tracking.dart';
export 'src/state/debug_state_watch.dart' hide debugStateTypeName;
export 'src/storage/debug_storage.dart';
export 'src/ui/debug_dark_mode_while_open.dart';
export 'src/ui/dk_ui.dart'
    show
        DkText,
        DkTextColor,
        DkTextStyle,
        DkTheme,
        DkColors,
        DkSpacing,
        DkButton,
        DkButtonSize,
        DkBottomSheet,
        DkToast,
        DkPanelPage;
export 'src/ui/widgets/debug_choice_chips.dart';
export 'src/ui/widgets/debug_confirm_sheet.dart';
export 'src/ui_overrides/debug_color_vision.dart';
export 'src/ui_overrides/debug_screen_size.dart' show DebugScreenSize;
export 'src/ui_overrides/debug_ui_overrides.dart';
export 'src/ui_overrides/debug_ui_overrides_scope.dart';
