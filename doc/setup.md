# Setup

How to wire devscope into an app, and every setting it takes.

- [go_router quick start](#go_router-quick-start)
- [Setup CLI](#setup-cli)
- [Configuration reference](#configuration-reference)
- [Environment and restart](#environment-and-restart)

## go_router quick start

With go_router, the navigator key and the observer go on `GoRouter`, and
the builder on `MaterialApp.router`. The three route callbacks feed the
Navigation tool, and tag calls, crashes and bug reports with the screen;
they read go_router's own state, so the kit needs no go_router
dependency (checked with go_router 16):

```dart
import 'package:devscope/devscope.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

final navigatorKey = GlobalKey<NavigatorState>();

final router = GoRouter(
  navigatorKey: navigatorKey,
  observers: [DevScope.navigatorObserver()], // a plain observer when off
  routes: [
    GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
  ],
);

/// The screen on top. `context.push` leaves the router's own `uri` at the
/// screen below, so a pushed one is read from its match.
String currentLocation() {
  final configuration = router.routerDelegate.currentConfiguration;
  if (configuration.matches.isEmpty) return 'unknown';
  final top = configuration.last;
  final uri = top is ImperativeRouteMatch ? top.matches.uri : configuration.uri;
  return uri.toString();
}

void main() {
  if (DebugKit.isEnabled) {
    DevScope.configure(
      DevScopeConfig(
        currentRouteLocation: currentLocation,
        routeStack: () => [
          for (final match
              in router.routerDelegate.currentConfiguration.matches)
            match.matchedLocation,
        ],
        openLocation: (context, location) async => router.go(location),
      ),
    );
    DevScope.attach(navigatorKey);
  }
  runApp(
    MaterialApp.router(
      routerConfig: router,
      builder: (context, child) {
        final app = child ?? const SizedBox.shrink();
        return DebugKit.isEnabled ? DebugUiOverridesScope(child: app) : app;
      },
    ),
  );
}
```

`routeStack` lists the top-level matches (a `ShellRoute` shows as one
entry; a route pushed with `push` shows its own location). The setup CLI
writes the key and observers for `GoRouter` too.

## Setup CLI

The setup command writes the wiring for you. Run it from your app's root
folder, after `flutter pub add devscope`:

```sh
dart run devscope:setup
```

| Option | What it does |
| --- | --- |
| `--folder=<path>` | Where to write the files, inside `lib/` (default `lib/core/debug/devscope`). |
| `--force` | Replace files the command wrote before. |
| `-h`, `--help` | Show the help. |

It reads `pubspec.yaml` (and `pubspec.lock`, for the Riverpod version) and
writes:

```
lib/core/debug/devscope/
├── devscope_setup.dart            configureDevScope(), navigator key, builder, observers
├── app_debug_modules.dart         your own tools (empty to start)
├── app_debug_quick_actions.dart   your quick actions (empty to start)
├── debug_provider_observer.dart   only with Riverpod 2 or 3
├── debug_bloc_observer.dart       only with bloc / flutter_bloc
├── debug_dio.dart                 only with Dio
└── README.md                      the remaining steps for this app
```

It finds every state library the app uses at once (Riverpod, Bloc,
Provider, GetX) and prints one line for each on what to do, then the lines
for `ValueNotifier`, streams and `setState`. See [State tool](state.md#state-tool).

The files are yours to edit. The command never edits your own files and
never overwrites a file it wrote before unless you pass `--force`.
`--folder` must be a folder inside `lib/`, written with `/`: the command
refuses a path with `\`, `:`, `#`, `?` or `%` (exit 64), and one that a
symbolic link under `lib/` takes outside it.

It then prints the few lines left to add by hand: call
`configureDevScope()` first in `main`, give your navigator (`MaterialApp`
or `GoRouter`) `navigatorKey: devScopeNavigatorKey` and
`devScopeNavigatorObservers()`, set `builder: devScopeBuilder` on
`MaterialApp`, and, if present, add `devScopeProviderObservers()` to the
root `ProviderScope` and call `addDevScopeInterceptors(dio)` on every
`Dio`. With Bloc, `configureDevScope()` sets `Bloc.observer` around the
observer already set, which still gets every callback, so set your own
observer first.

## Configuration reference

`DevScopeConfig` holds everything the kit needs from your app. Every
field is optional.

| Field | Type | Default | Purpose |
| --- | --- | --- | --- |
| `talker` | `Talker` | a new `TalkerFlutter.init()` | Where the kit reads logs and errors from, and writes its own. |
| `environment` | `DebugKitEnvironmentInfo Function()` | name `'not set'` | The server the app talks to; shown in the header, App info and bug reports. Its `isProduction` turns Edit and resend off. |
| `extraModules` | `List<DebugModule>` | `[]` | Your own tools, shown after the built-in ones. Ids must be unique. |
| `hiddenModuleIds` | `Set<String>` | `{}` | Built-in tools to hide, by id (see below). |
| `quickActions` | `DebugKitQuickActionsBuilder?` | `null` | Builds the Quick actions section. |
| `activeStateRows` | `Map<String, String> Function()?` | `null` | What the app is faking now (mock data, a test account), added to each bug report. |
| `requestSender` | `DebugKitRequestSender?` | `null` | Sends a call again through your HTTP client. Edit and resend is hidden without it. |
| `currentRouteLocation` | `String Function()?` | `null` | The current route; calls, crashes, slow frames and bug reports are tagged with it (masked). Read on every frame while the Performance tool is not hidden: keep it a plain read. For go_router, see [go_router quick start](#go_router-quick-start). |
| `routeStack` | `List<String> Function()?` | `null` | The route stack, bottom first, for the Navigation tool. |
| `openLocation` | `Future<void> Function(BuildContext, String)?` | `null` | Opens an in-app location from the Navigation tool. |
| `openDeepLink` | `FutureOr<void> Function(Uri)?` | `null` | Your app's own link handler. The Deep links tool is hidden when this and `onTestNotification` are null. See [Deep links](custom_tools.md#deep-links-and-notifications). |
| `deepLinks` | `Map<String, String>` | `{}` | Links to offer in the Deep links tool, by name. |
| `onTestNotification` | `FutureOr<void> Function(DebugTestNotification)?` | `null` | Handles a push notification written in the Deep links tool. See [Test notifications](custom_tools.md#test-notifications). |
| `testNotifications` | `Map<String, DebugTestNotification>` | `{}` | Notifications to offer there, by name. |
| `onBugButtonLongPress` | `void Function(BuildContext)?` | `null` | What a long press on the bug button does. |
| `readThemeMode` | `ThemeMode Function()?` | `null` | Reads the app's theme mode. Set it together with `writeThemeMode`. |
| `writeThemeMode` | `void Function(ThemeMode)?` | `null` | Sets the app's theme mode: enables the theme switch and darkens the app while a debug page is open. |
| `permissions` | `Map<String, Permission>?` | camera, location when in use, contacts, microphone, notification | The permissions the Device tool lists, by label. `Permission` is exported by the kit. |
| `clearImageCaches` | `Future<void> Function()?` | `null` | Clears your own image caches when the Performance tool clears the image cache. |
| `featureFlags` | `List<DebugFeatureFlag>` | `[]` | Your feature flags. The Feature flags tool is hidden when empty. |
| `storages` | `List<DebugStorage>` | `[]` | Where the app keeps data on the device. The Storage tool is hidden when empty. See [Storage](custom_tools.md#storage). |
| `currentUser` | `FutureOr<Map<String, Object?>?> Function()?` | `null` | The signed-in user's fields. The Current user tool is hidden when null. See [Current user](custom_tools.md#current-user). |
| `clearAppData` | `FutureOr<void> Function()?` | `null` | Erases what the app keeps on the device, for the Start fresh tool. See [Start fresh](custom_tools.md#start-fresh). |
| `environments`, `switchEnvironment` | `List<DebugKitEnvironmentInfo>`, `FutureOr<void> Function(DebugKitEnvironmentInfo)?` | `[]`, `null` | The servers the app can use, and how it switches; set both or neither. See [Environment](custom_tools.md#environment). |
| `usesDebugClock` | `bool` | `false` | Set it when the app reads the time with `DebugClock.now()`. The Clock tool is hidden otherwise. See [Clock](custom_tools.md#clock). |
| `usesDebugAppVersion` | `bool` | `false` | Set it when the app hands its version to `DebugAppVersion.of()` where it checks for an update. The App version tool is hidden otherwise. See [App version](custom_tools.md#app-version). |
| `recordsTapLabels` | `bool` | `true` | Names taps on the Timeline by the button's text or tooltip. `false` names every tap by its widget type. |
| `opensOnShake` | `bool` | `true` | Whether shaking the device opens the panel. In a QA build, only when `qaAccess` allows it too. |
| `recordsCrashes` | `bool` | `true` | Records uncaught errors as crashes, kept across restarts. |
| `capturesScreenshots` | `bool` | `true` | Whether opening the panel captures the screen for the bug report. Turn it off for apps with secure screens: bug reports then carry no screenshot, and no steps can be recorded. |
| `redaction` | `DebugKitRedactionRules` | built-in rules only | Your own field names and phone formats to mask. Added to the rules set with `SensitiveDataRedactor.configureAppRules`, never in their place. |
| `homeTitle` | `String` | `'Debug tools'` | The title of the panel's home. |
| `logger` | `DevLoggerConfig?` | `null` (the logger keeps its own settings) | Configures `DevLogger` from `configure`, in every build. See [Logging](logging.md#logging). |
| `mocks` | `DevMockConfig?` | `null` | The app's mocks, served by the Mocks tool. Build it inside `if (DebugKit.isEnabled)`. The Mocks tool is hidden when null. See [Mocks](mocks.md#mocks). |
| `qaAccess` | `DevScopeQaAccess?` | `null` | A PIN or your own check (biometrics, SSO) asked before the panel opens. **Required in a QA build**, optional in debug builds. See [QA builds](release_and_qa_builds.md#qa-builds-testflight-app-distribution). |

**Built-in tool ids** for `hiddenModuleIds`: `logs`, `network-inspector`,
`errors`, `crashes`, `timeline`, `state`, `storage`, `performance`,
`device`, `app-info`, `bug-report`, `network-chaos`, `mocks`, `feature-flags`,
`ui-accessibility`, `navigation`, `deep-links`, `current-user`,
`clock`, `app-version`, `start-fresh`, `environment`. An unknown id fails an
assert in debug builds.

Hiding a tool that records also stops its recorder:

- `timeline`: no taps, screens or steps are recorded.
- `deep-links`: no notification is kept.
- `performance`: frame timings are not collected.
- `crashes`: `FlutterError.onError` and `PlatformDispatcher.onError` are
  left untouched.
- `network-inspector`: the Dio capture interceptor passes calls straight
  on without recording them.
- `network-chaos`: the Dio chaos interceptor injects no fault.
- `clock`: `DebugClock.now()` is the real time.
- `app-version`: `DebugAppVersion.of()` gives the installed version.
- `state`: `DebugStateLog` records nothing, `watch` follows nothing and
  `DebugStateTracking` records nothing (the Riverpod and Bloc observers'
  calls are no-ops).
- `mocks`: no request is mocked, even with `mocks` set and the mocks
  turned on; every call goes to the network.

`DevScope.dioInterceptors()` still returns the same interceptors; a
hidden tool's interceptor passes calls straight on. Shake to open is not a
tool: turn it off with `opensOnShake: false`.

**`DebugKitEnvironmentInfo`**: `name` (required), `buildName`, `baseUrl`,
`isSwitched` (the panel switched it for this run) and `isProduction`.

**`DebugKitRedactionRules`**: `extraSecretKeys`, `extraPartialKeys` and
`phonePatterns`. See [Masking personal data](security.md#masking-personal-data).

**`DevScope` API**

| Member | What it does |
| --- | --- |
| `configure(config)` | Sets the kit up. Call it once, first in `main`. |
| `attach(navigatorKey)` | Shows the bug button over that navigator. |
| `open()`, `close()` | Opens or closes the panel from code. |
| `isOpen` | A `ValueListenable<bool>` that is true while the panel is open. |
| `navigatorObserver()` | Records screen changes on the Timeline, and the closed pages for the Performance tool's [leak check](performance.md). Give each navigator its own. |
| `addDioInterceptors(dio)` | Adds capture first and chaos then mocks last to a `Dio`; adds nothing the second time, nothing when the kit is off. |
| `dioInterceptors()` | The interceptors for a `Dio`: always capture, chaos and mocks when the kit is on (the mock interceptor passes every call on until mocks are configured and on). Empty when the kit is off. |
| `talker`, `config`, `moduleRegistry` | The configured logger, config and tools (`moduleRegistry.modules`, `moduleById(id)`; read-only). |
| `clearPersistedData()` | Deletes the saved crashes, on disk and in memory, and the Mocks tool's kept choices (`devscope_mocks.json`; `DevMocks.instance.clearPersistedSelection()` alone). Call it on sign-out, or when a shared test device changes hands. Does nothing when the kit is off. |
| `reset()` | Back to the state before `configure`, the logger's settings included. For tests only. |

**`DevLogger` API**

| Member | What it does |
| --- | --- |
| `DevLogger(tag)`, `DevLogger.root`, `child(name)` | A logger for a tag; the untagged one; a logger for `tag.name`. |
| `verbose`, `debug`, `info`, `warning`, `error`, `critical`, `log(level, …)` | Log a message (or a function that builds it), with optional `error`, `stackTrace` and `fields`. |
| `isEnabledFor(level)` | Whether that level would be logged now. |
| `DevLogger.configure(config)`, `DevLogger.config` | Set or read the settings (`DevLoggerConfig`). |
| `DevLogger.flush()` | Sends repeat and drop counts held back, and flushes every sink. |
| `DevLogger.isReleaseMode` | Whether it runs as in a release build (release and profile). |

## Environment and restart

Tell the panel which server the app uses:

```dart
environment: () => DebugKitEnvironmentInfo(
  name: 'staging',
  buildName: 'dev', // optional: the build's own, when switched
  baseUrl: 'https://staging.example.com',
  isSwitched: false, // true when switched for this run
  isProduction: false, // true turns Edit and resend off
),
```

`isProduction` turns off Edit and resend only. Chaos, mocks, flag
overrides and quick actions stay available. For a debug build that must
talk to production, build it with `--dart-define=DEBUG_KIT=false` instead.

To let testers switch servers from the panel, see
[Environment](custom_tools.md#environment).

To restart the app in place (for example after switching servers or
turning on mock data), wrap it in `DebugAppRestartScope` and call
`DebugAppRestart.instance.restart()`:

```dart
runApp(
  DebugKit.isEnabled
      ? DebugAppRestartScope(builder: () => const MyApp())
      : const MyApp(),
);
```

The scope rebuilds everything `builder` returns, including a
`ProviderScope` placed inside it, and attaches the bug button again. Keep
anything that caches the server address inside `builder`, or it survives
the restart. `onRestarted` and `DebugAppRestart.instance.restarted` notify
after each restart. The scope also marks what the bug report screenshots.
