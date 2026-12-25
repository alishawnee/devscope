import 'dart:async';

import 'package:devscope/src/deep_links/debug_test_notification.dart';
import 'package:devscope/src/flags/debug_feature_flags.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/logger/dev_default_talker.dart';
import 'package:devscope/src/logger/dev_logger_config.dart';
import 'package:devscope/src/mock/app/dev_mock_config.dart';
import 'package:devscope/src/qa/devscope_qa_access.dart';
import 'package:devscope/src/storage/debug_storage.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// What the debug kit shows about the environment the app talks to.
@immutable
class DebugKitEnvironmentInfo {
  const DebugKitEnvironmentInfo({
    required this.name,
    this.buildName,
    this.baseUrl = '',
    this.isSwitched = false,
    this.isProduction = false,
  });

  /// The environment in use now, as shown (`dev (UAT)`, `staging`).
  final String name;

  /// The environment the build was made for, when it differs from [name].
  final String? buildName;

  final String baseUrl;

  /// True when the debug panel switched the environment for this run.
  final bool isSwitched;

  /// True in production: Edit and resend is off there, so a tester cannot
  /// send a real request again by mistake. In a QA build
  /// (`DebugKit.isQaBuild`) the panel does not open at all while it is
  /// true.
  final bool isProduction;
}

/// The app's own masking rules, added to the built-in ones.
///
/// `DevScope.configure` adds them to the rules set before with
/// `SensitiveDataRedactor.configureAppRules` (which an app calls in every
/// build, for release logging): field names are merged, and
/// [phonePatterns] replaces the phone formats only when it is not null. So
/// a configuration without `redaction:` never drops the app's rules.
@immutable
class DebugKitRedactionRules {
  const DebugKitRedactionRules({
    this.extraSecretKeys = const {},
    this.extraPartialKeys = const {},
    this.phonePatterns,
  });

  /// Field names masked whole (`merchantPin`, `apiKey`).
  final Set<String> extraSecretKeys;

  /// Field names kept to their last four characters (`walletId`).
  final Set<String> extraPartialKeys;

  /// The phone formats to mask in free text; international numbers only
  /// when null. Add the country's local format, for example
  /// `SensitiveDataRedactor.iraqiMobilePattern`.
  final List<RegExp>? phonePatterns;
}

/// One tile in the debug home's Quick actions.
@immutable
class DebugKitQuickAction {
  const DebugKitQuickAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.accentColor,
    this.statusLabel,
    this.isBusy = false,
    this.isEnabled = true,
  });

  final String label;
  final IconData icon;
  final Future<void> Function(BuildContext context) onTap;
  final Color? accentColor;
  final String? statusLabel;
  final bool isBusy;
  final bool isEnabled;
}

/// Turns a list of quick actions into the home's Quick actions section.
typedef DebugKitQuickActionsSection =
    Widget Function(List<DebugKitQuickAction> actions);

/// Builds the Quick actions section with any state management: read the
/// app's state, list the actions, and hand them to [showActions]. Wrap it
/// in the app's own builder to rebuild when the state changes:
///
/// ```dart
/// // Plain list
/// quickActions: (context, showActions) => showActions([...]),
/// // Riverpod
/// quickActions: (context, showActions) => Consumer(
///   builder: (context, ref, _) => showActions(actionsFor(ref)),
/// ),
/// // Bloc
/// quickActions: (context, showActions) => BlocBuilder<SessionCubit, SessionState>(
///   builder: (context, session) => showActions(actionsFor(session)),
/// ),
/// // ChangeNotifier, ValueNotifier, GetX controller with update()
/// quickActions: (context, showActions) => ListenableBuilder(
///   listenable: session,
///   builder: (context, _) => showActions(actionsFor(session)),
/// ),
/// ```
typedef DebugKitQuickActionsBuilder =
    Widget Function(
      BuildContext context,
      DebugKitQuickActionsSection showActions,
    );

/// Sends a call again through the app's own HTTP client, so it carries the
/// current sign-in and interceptors. Returns the response body.
typedef DebugKitRequestSender =
    Future<Object?> Function({
      required String method,
      required String url,
      required Map<String, dynamic> headers,
      Object? body,
    });

/// Everything the kit needs from the app. Set once with
/// `DevScope.configure` before `runApp`.
class DevScopeConfig {
  /// Every value is optional; each field says what it does and its default.
  /// [talker] is a new [buildDefaultTalker] (5,000 lines, chunked and
  /// colored console lines that `flutter run` shows on every platform) and
  /// [environment] one named
  /// "not set" when not given. Asserts (debug builds) check that
  /// [extraModules] have distinct ids, [storages] distinct names, and that
  /// [readThemeMode] and [writeThemeMode] are set together.
  DevScopeConfig({
    Talker? talker,
    DebugKitEnvironmentInfo Function()? environment,
    this.extraModules = const [],
    this.hiddenModuleIds = const {},
    this.quickActions,
    this.activeStateRows,
    this.requestSender,
    this.currentRouteLocation,
    this.routeStack,
    this.openLocation,
    this.openDeepLink,
    this.deepLinks = const {},
    this.onTestNotification,
    this.testNotifications = const {},
    this.onBugButtonLongPress,
    this.readThemeMode,
    this.writeThemeMode,
    this.permissions,
    this.clearImageCaches,
    this.featureFlags = const [],
    this.storages = const [],
    this.clearAppData,
    this.environments = const [],
    this.switchEnvironment,
    this.currentUser,
    this.usesDebugClock = false,
    this.usesDebugAppVersion = false,
    this.recordsTapLabels = true,
    this.opensOnShake = true,
    this.recordsCrashes = true,
    this.capturesScreenshots = true,
    this.redaction = const DebugKitRedactionRules(),
    this.homeTitle = 'Debug tools',
    this.logger,
    this.mocks,
    this.qaAccess,
  }) : assert(
         extraModules.map((module) => module.id).toSet().length ==
             extraModules.length,
         'Two extraModules share an id',
       ),
       assert(
         storages.map((storage) => storage.name).toSet().length ==
             storages.length,
         'Two storages share a name',
       ),
       assert(
         environments.map((environment) => environment.name).toSet().length ==
             environments.length,
         'Two environments share a name',
       ),
       assert(
         environments.isEmpty == (switchEnvironment == null),
         'Set environments and switchEnvironment together',
       ),
       assert(
         (readThemeMode == null) == (writeThemeMode == null),
         'Set readThemeMode and writeThemeMode together',
       ),
       talker = talker ?? buildDefaultTalker(),
       environment =
           environment ??
           (() => const DebugKitEnvironmentInfo(name: 'not set'));

  /// Where the kit reads logs and errors from, and writes its own.
  final Talker talker;

  final DebugKitEnvironmentInfo Function() environment;

  /// The app's own tools, shown after the built-in ones.
  final List<DebugModule> extraModules;

  /// Built-in tools to leave out, by id: `logs`, `network-inspector`,
  /// `errors`, `performance`, `device`, `app-info`, `bug-report`,
  /// `network-chaos`, `ui-accessibility`, `navigation`, `timeline`, `state`,
  /// `feature-flags`, `crashes`, `mocks`, `storage`, `deep-links`,
  /// `current-user`, `clock`, `app-version`, `start-fresh`, `environment`.
  /// An id that names no built-in tool fails an assert in debug builds.
  ///
  /// A hidden tool's recorder does not run either: `timeline` (taps,
  /// screens and steps), `performance` (frame timings), `crashes` (the
  /// error handlers are left alone), `network-inspector` (no call is
  /// captured), `network-chaos` (no fault is injected), `deep-links` (no
  /// notification is kept), `clock` (the app's time is the real one),
  /// `app-version` (the app gets its installed version) and `mocks` (no
  /// request is mocked, even when [mocks] is set).
  final Set<String> hiddenModuleIds;

  final DebugKitQuickActionsBuilder? quickActions;

  /// What the app is faking now (mock data, a test account), added to each
  /// bug report so a reader knows whether a bug is real.
  final Map<String, String> Function()? activeStateRows;

  /// Needed for Edit and resend; the inspector hides it when null.
  final DebugKitRequestSender? requestSender;

  /// The app's current route (for example `GoRouter`'s location); calls and
  /// bug reports are tagged with it. Masked before it is kept.
  final String Function()? currentRouteLocation;

  /// The app's route stack, bottom first, for the Navigation tool.
  final List<String> Function()? routeStack;

  /// Opens an in-app location from the Navigation tool (for example
  /// `GoRouter.of(context).go`); the field is hidden when null.
  final Future<void> Function(BuildContext context, String location)?
  openLocation;

  /// Opens a link from the Deep links tool (hidden when this and
  /// [onTestNotification] are null): the app's own handler, the one a
  /// tapped notification or an outside link reaches, so the tool tests the
  /// real path. It gets a full link (`myapp://orders/5`) or an in-app path
  /// (`/orders/5`). The panel is closed first.
  final FutureOr<void> Function(Uri link)? openDeepLink;

  /// Links to offer in the Deep links tool, by name.
  final Map<String, String> deepLinks;

  /// Handles a push notification written in the Deep links tool: hand it to
  /// the app's own code for a received message, or for a tapped one when
  /// `isTapped` is set, so the tool tests the real path without a push
  /// server. The panel is closed first.
  final FutureOr<void> Function(DebugTestNotification notification)?
  onTestNotification;

  /// Notifications to offer there, by name, with the payload the app's
  /// backend sends.
  final Map<String, DebugTestNotification> testNotifications;

  /// What a long press on the bug button does (for example a theme or
  /// language switch); nothing when null.
  final void Function(BuildContext context)? onBugButtonLongPress;

  /// The app's theme mode, for the UI tool's theme switch and to turn the
  /// app dark while a debug page is open; both or neither (an assert checks
  /// it).
  final ThemeMode Function()? readThemeMode;
  final void Function(ThemeMode themeMode)? writeThemeMode;

  /// The permissions the Device tool lists, by label; a common set when
  /// null.
  final Map<String, Permission>? permissions;

  /// Empties the app's own image caches (for example network images saved
  /// on disk) when the Performance tool clears the image cache.
  final Future<void> Function()? clearImageCaches;

  /// The app's feature flags, for the Feature flags tool (hidden when
  /// empty). Read them with `DebugFeatureFlags.instance.isEnabled(key)`.
  final List<DebugFeatureFlag> featureFlags;

  /// Where the app keeps data on the device, for the Storage tool (hidden
  /// when empty). Values are shown masked; a storage without `write` and
  /// `remove` is read-only.
  final List<DebugStorage> storages;

  /// Erases what the app keeps on the device, for the Start fresh tool:
  /// preferences, secure storage, databases, files, the signed-in session.
  /// Called after the entries of the [storages] that can delete are erased,
  /// so it only needs what they do not cover. The tool is hidden with
  /// neither.
  final FutureOr<void> Function()? clearAppData;

  /// The servers the app can talk to, for the Environment tool (hidden
  /// when empty). The one with the name [environment] gives is in use. A QA
  /// build never switches to production (`isProduction`, or a host of
  /// `DevScopeQaAccess.productionHosts`).
  final List<DebugKitEnvironmentInfo> environments;

  /// Makes the app use one of the [environments]: save the choice where the
  /// app reads its server when it starts, and sign out. The kit then starts
  /// the app again (`DebugAppRestartScope`), or asks the tester to.
  final FutureOr<void> Function(DebugKitEnvironmentInfo environment)?
  switchEnvironment;

  /// The signed-in user, for the Current user tool (hidden when null): the
  /// fields a ticket needs, by name (`userId`, `accountType`, `token`).
  /// Return null when no one is signed in. Called each time the tool opens;
  /// shown and copied masked, never kept.
  final FutureOr<Map<String, Object?>?> Function()? currentUser;

  /// Whether the app reads the time with `DebugClock.now()` instead of
  /// `DateTime.now()`: the Clock tool, which moves that time, is hidden
  /// otherwise.
  final bool usesDebugClock;

  /// Whether the app hands its version to `DebugAppVersion.of()` where it
  /// checks for an update: the App version tool, which changes that version,
  /// is hidden otherwise.
  final bool usesDebugAppVersion;

  /// Whether the timeline names a tap by the tapped control's text or
  /// tooltip (after masking). Turn it off when list rows show names that the
  /// redactor cannot recognise: taps are then named by the control's type.
  final bool recordsTapLabels;

  /// Whether shaking the device opens the panel (like a tap on the bug
  /// button). Off in tests and for apps that use shake themselves.
  ///
  /// In a QA build (`DebugKit.isQaBuild`) a shake opens the panel only
  /// when `DevScopeQaAccess.opensOnShake` is on too.
  final bool opensOnShake;

  /// Whether uncaught errors are recorded as crashes (kept across restarts,
  /// masked). Set the app's own `FlutterError.onError` and
  /// `PlatformDispatcher.onError` before `DevScope.configure`: the kit
  /// wraps them, and they still run.
  final bool recordsCrashes;

  /// Whether opening the panel captures the screen for the bug report.
  ///
  /// The capture is an in-app render: it ignores Android's `FLAG_SECURE`
  /// and iOS secure text entry, so screens with card numbers, balances or
  /// payment codes are captured too. Turn it off for apps with such
  /// screens: the panel then opens without a capture, bug reports carry no
  /// screenshot, and no steps can be recorded.
  final bool capturesScreenshots;

  /// The app's own field names and phone formats to mask, added to the
  /// ones set with `SensitiveDataRedactor.configureAppRules`; see
  /// [DebugKitRedactionRules].
  final DebugKitRedactionRules redaction;

  final String homeTitle;

  /// The configuration of `DevLogger`, set by `DevScope.configure` with
  /// `DevLogger.configure`, in every build; null leaves the logger as it is
  /// (its defaults, or what `DevLogger.configure` set).
  ///
  /// An app that configures the kit only in debug builds calls
  /// `DevLogger.configure` itself for a logger that must log in release.
  final DevLoggerConfig? logger;

  /// The mocks the app can answer its requests with, from the Mocks tool
  /// (`DevMocks`); null for none (the tool is then hidden, and the mock
  /// interceptor of `DevScope.dioInterceptors()` passes every request
  /// on).
  ///
  /// Build it only behind `DebugKit.isEnabled`, like the rest of the
  /// configuration, so a release build keeps neither the mocks nor their
  /// source (a `DevMockSource.generated` map):
  ///
  /// ```dart
  /// mocks: DebugKit.isEnabled
  ///     ? const DevMockConfig(
  ///         source: DevMockSource.generated(devGeneratedMocks),
  ///       )
  ///     : null,
  /// ```
  ///
  /// To check a release build, `tool/check_release_excludes_debug_kit.sh`
  /// looks for the text the generated map starts with
  /// (`DevMockSet.sentinelValue`).
  final DevMockConfig? mocks;

  /// Who may open the panel: a PIN, or the app's own check (biometrics,
  /// SSO), asked before the panel opens and kept unlocked in memory for
  /// `DevScopeQaAccess.lockAfter`.
  ///
  /// REQUIRED in a QA build (`DebugKit.isQaBuild`): without it the panel
  /// stays inert, with a warning in the log. Optional in a debug build:
  /// null (the default) opens the panel with no prompt, as before.
  ///
  /// It also holds a QA build's other choices: the production hosts the
  /// panel refuses to open against, and whether a shake opens it. See the
  /// README's "QA builds".
  final DevScopeQaAccess? qaAccess;
}
