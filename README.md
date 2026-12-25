# devscope

[![pub package](https://img.shields.io/pub/v/devscope.svg)](https://pub.dev/packages/devscope)
[![pub likes](https://img.shields.io/pub/likes/devscope)](https://pub.dev/packages/devscope/score)
[![pub points](https://img.shields.io/pub/points/devscope)](https://pub.dev/packages/devscope/score)
[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/alishawnee/devscope/blob/main/LICENSE)
[![platform](https://img.shields.io/badge/platform-android%20%7C%20ios%20%7C%20web-lightgrey)](#platform-support)

An in-app debug panel for Flutter apps that is compiled out of release
builds. A draggable bug button, or a shake of the device, opens one panel
with everything a developer or tester needs: logs, a masked network
inspector, network chaos and mocks, crashes, a timeline of what the tester
did, the app's state, feature flag overrides, an annotated bug report, UI
and accessibility checks, performance, and device details. It works with
any state management, any router and any HTTP client, has no backend, and
sends nothing anywhere.

<p>
  <img src="doc/screenshots/demo.gif" width="260" alt="Turning on mocks in the panel: the same request answers 404, then 200 from a mock">
</p>
<p>
  <img src="doc/screenshots/home.png" width="200" alt="Debug panel home">
  <img src="doc/screenshots/network_inspector.png" width="200" alt="Network inspector">
  <img src="doc/screenshots/network_call.png" width="200" alt="A network call, masked">
  <img src="doc/screenshots/network_chaos.png" width="200" alt="Network chaos">
</p>
<p>
  <img src="doc/screenshots/mocks.png" width="200" alt="Mocks with a scenario">
  <img src="doc/screenshots/bug_report.png" width="200" alt="Bug report with an annotated screenshot">
  <img src="doc/screenshots/ui_accessibility.png" width="200" alt="UI and accessibility tools">
</p>

## Features

| Tool | What it does |
| --- | --- |
| **Quick actions** | Your own one-tap buttons at the top of the panel (mock data, test sign-in, log out). |
| **Logs** | Talker's log screen with filters, for everything written to the kit's `Talker`, masked. |
| **Logger** | `DevLogger`: tagged, with levels and filters per tag, and masked before every output. Optional. In release builds it logs only to the outputs you opt in. |
| **Network inspector** | Every call, masked when captured. Search, filters, JSON tree, cURL, HAR export, "mock this response", edit and resend, and the slowest endpoints to copy for the backend team. |
| **Network chaos** | A slow, unstable or missing network in one tap; delay, offline, lost requests, timeout, 401, 500, per-endpoint mock answers, and a one-time session expiry. In memory only. |
| **Mocks** | Your API's answers from mock files in your repository: served in the app (Dio), by `dart run devscope:mock serve`, or by WireMock in Docker. Scenarios, state, templates, faults; imports from Bruno, Postman, OpenAPI, HAR and WireMock, with real data replaced. |
| **Errors** | Uncaught and logged errors with their stack traces. |
| **Crashes** | Uncaught errors with the screen and the steps before them, masked, kept across restarts for 7 days. |
| **Timeline** | What the tester did, in order: screens, taps, calls, errors, and the app going to the background and back. |
| **State** | Riverpod providers, Blocs, Cubits, notifiers, GetX values and `setState` screens: status, change count, last values. |
| **Storage** | What the app keeps on the device, masked: SharedPreferences, secure storage, Hive, database tables. Search, change or delete an entry. |
| **Current user** | Who is signed in: the fields your app gives, masked, copied in one tap with the device, version and environment for a ticket. |
| **Clock** | Move the app's time forward, back or to a date, to see a session, an offer or a code expire without waiting. For what the app reads with `DebugClock.now()`. |
| **App version** | Make the app take itself for an old version, to see its "update the app" screens on the real server. For what the app reads with `DebugAppVersion.of()`. |
| **Environment** | Switch the server the app talks to (dev, staging…) without another build. Never production in a QA build. |
| **Start fresh** | Erases the app's data and starts it again as if just installed, to test the first launch without reinstalling. Asks first. |
| **Feature flags** | Override the app's flags for this run; see whether each value is an override, remote or the default. |
| **Report a bug** | The screen, marked up by hand, a recording of the steps with the taps (up to a minute, no permission asked), a description, device and app details, and recent logs and calls, their texts masked, shared through the share sheet. |
| **UI and accessibility** | Widget inspector, tap targets under 48 x 48, cut-off text, screen reader view, text scale up to 2x, the app on a small phone or a tablet, forced text direction, color vision simulation, layout grid and bounds, slow animations, touch indicators. |
| **Performance** | Startup time, frame times, slow frames and the screens they were on, memory and image cache, and the images on the open pages, the heaviest first, with the size to decode each at, and the closed pages still in memory (leaks). Runs the app as an old phone would. |
| **Device and App info** | Model, system, screen, accessibility settings, permission statuses, version, build and environment. |
| **Navigation** | The route stack, and open any in-app location. |
| **Deep links** | Open any deep link and see where it lands; the push notifications received, with their payload, masked, and their link to try again. Send the app a test notification without a push server. |
| **Setup CLI** | `dart run devscope:setup` writes the setup code for the libraries your app uses. |
| **DevTools hooks** | Read-only VM service extensions for logs, calls, timeline, state and crashes. |

## Install

```sh
flutter pub add devscope
```

Requires Flutter 3.44 or later (Dart 3.12).

## Set up with AI

Copy this prompt into your AI coding assistant (Claude Code, Cursor,
Copilot...), opened in your app's folder. It checks what your app uses, runs
the setup command, and shows you its edits before it makes them.

```text
Set up the devscope package (an in-app debug panel) in this Flutter app.

1. Look at the project first and tell me what you found: the Flutter version
   (devscope needs 3.44 or later), the state management, the router, the
   HTTP clients, any existing navigator key, and every entry point (main.dart,
   main_dev.dart...). If the Flutter version is too old, stop and tell me.
   Run `flutter analyze` and `flutter test` too, to know what fails already.
2. Run `flutter pub add devscope`, then `dart run devscope:setup`. The
   command writes files to lib/core/debug/devscope/ and never edits mine.
3. Read lib/core/debug/devscope/README.md. It lists the steps left for this
   app. Show me the edits you plan, and wait for my OK.
4. Apply them, with these rules (where that README differs, these win):
   - Keep my own navigator key, observers, builder and interceptors. Add
     devscope next to them, never in their place. If I have a navigator key,
     call configureDevScope(navigatorKey: myKey), and still add
     devScopeNavigatorObservers(). If I have a builder, call
     devScopeBuilder(context, child) inside it, around the child.
   - Call configureDevScope() early in main(), before runApp(), but after any
     ensureInitialized() and after I set Bloc.observer, FlutterError.onError
     or PlatformDispatcher.onError: devscope wraps them.
   - Call addDevScopeInterceptors(dio) on every Dio, after my interceptors.
   - For package:http or another client, record the calls with
     DebugNetworkRecorder, as in
     https://github.com/alishawnee/devscope/blob/main/doc/networking.md
   - Do not remove the DebugKit.isEnabled checks, and do not set
     DEVSCOPE_QA_BUILD: devscope must stay out of release builds.
   - Do not change anything unrelated.
5. Run `flutter analyze` and `flutter test` again, and fix what your changes
   broke.
6. Finish with a short summary: the files you changed, what is connected
   (network, state, navigation), and what I still have to do by hand. Tell me
   to run the app in debug mode and tap the bug button or shake the device.

Setup guide: https://github.com/alishawnee/devscope/blob/main/doc/setup.md
Problems: https://github.com/alishawnee/devscope/blob/main/doc/troubleshooting.md
```

Prefer to do it yourself? Follow the quick start.

## Quick start (60 seconds)

A complete `lib/main.dart`. Run it in debug mode, then tap the bug button
or shake the device.

```dart
import 'package:devscope/devscope.dart';
import 'package:flutter/material.dart';

final navigatorKey = GlobalKey<NavigatorState>();

void main() {
  if (DebugKit.isEnabled) {
    DevScope.configure(DevScopeConfig());
    DevScope.attach(navigatorKey); // shows the bug button
  }
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      navigatorObservers: [DevScope.navigatorObserver()],
      builder: (context, child) {
        final app = child ?? const SizedBox.shrink();
        return DebugKit.isEnabled ? DebugUiOverridesScope(child: app) : app;
      },
      home: const Scaffold(body: Center(child: Text('Hello'))),
    );
  }
}
```

- `DebugKit.isEnabled` is a compile-time constant, `false` in profile and
  release builds, so the compiler removes everything behind it.
- `DevScope.attach` retries each frame until the navigator exists, so it
  works before or after `runApp`.
- `DevScope.navigatorObserver()` puts screens on the Timeline and finds the
  pages that leak; `DebugUiOverridesScope` makes the UI and accessibility
  switches work.

Two shortcuts:

- **Using go_router?** Copy the
  [go_router quick start](https://github.com/alishawnee/devscope/blob/main/doc/setup.md#go_router-quick-start).
- **Prefer generated code?** `dart run devscope:setup` writes the
  wiring for the libraries your app uses. See
  [Setup CLI](https://github.com/alishawnee/devscope/blob/main/doc/setup.md#setup-cli).

## Networking

With Dio, add the kit after your own interceptors:

```dart
final dio = Dio()..interceptors.add(AuthInterceptor()); // yours first
DevScope.addDioInterceptors(dio); // does nothing when the kit is off
```

Other clients (`package:http`, Chopper, GraphQL) record their calls with
`DebugNetworkRecorder`; network chaos is Dio only. See
[Networking and network chaos](https://github.com/alishawnee/devscope/blob/main/doc/networking.md).

## State tool

The kit works with any state management and depends on none of them:

| You use | What to do |
| --- | --- |
| Riverpod | Run the setup CLI, then add `devScopeProviderObservers()` to the root `ProviderScope`. |
| Bloc / Cubit | The setup CLI writes a global observer, or `DebugStateLog.instance.watch(cartCubit)`. |
| Provider, GetX, `ValueNotifier`, `Stream` | `DebugStateLog.instance.watch(source)` |
| `setState` | Mix `DebugStateTracking` into the `State`. |

See [State tool](https://github.com/alishawnee/devscope/blob/main/doc/state.md).

## Mocks

Answer API calls from YAML files in your repository: inside the app (Dio),
from a local server, or from WireMock in Docker.

```sh
dart run devscope:mock init      # creates mocks/ with an example
dart run devscope:mock validate  # checks the files
dart run devscope:mock serve     # http://127.0.0.1:8080
dart run devscope:mock start     # the same mocks in WireMock (Docker)
```

To keep every request on the device while the mocks are on, set `unmatched`
in code. Written only in `dev_mocks.yaml`, it is not known until that file is
read, so a request could still reach the real API when the mocks cannot be
read:

```dart
DevMockConfig(
  source: DevMockSource.assets('mocks'),
  unmatched: const DevMockUnmatched.error(),
)
```

The mocks import from Bruno, Postman, OpenAPI, HAR and WireMock. See the
[mocks guide](https://github.com/alishawnee/devscope/blob/main/doc/mocks.md) and the
[file format](https://github.com/alishawnee/devscope/blob/main/doc/mocks_format.md).

## Logging

```dart
import 'package:devscope/dev_logger.dart';

const log = DevLogger('payments');

log.info('Paying', fields: {'amount': payment.amount});
log.error('Payment failed', error: error, stackTrace: stackTrace);
```

`DevLogger` is optional, masks every line before any output, and logs
nothing in release builds unless you add a sink with
`runsInRelease: true`. See [Logging](https://github.com/alishawnee/devscope/blob/main/doc/logging.md).

## Release and QA builds

**The panel is debug-build only by default.** `DebugKit.isEnabled` is a
compile-time constant, so profile and release builds drop the kit's Dart
code. Guard your own debug code with it too. Two things still ship: the
native code of the kit's plugins, and mock files you bundle as Flutter
assets (use `DevMockSource.generated` behind `DebugKit.isEnabled` instead).

Check the artifact you upload with
[`tool/check_release_excludes_debug_kit.sh`](https://github.com/alishawnee/devscope/blob/main/doc/release_and_qa_builds.md#release-build-guarantee-and-ci-check).

Builds from TestFlight or Firebase App Distribution are release builds, so
they have no panel. For testers there, make an opt-in
[QA build](https://github.com/alishawnee/devscope/blob/main/doc/release_and_qa_builds.md#qa-builds-testflight-app-distribution), with an
expiry date and an access PIN. **Never upload a QA build to a store.**

## Security

Data is masked before it is stored, shown or exported, and nothing leaves
the device unless someone shares or copies it, or connects a debugger.
Know the limits:

- **Masking is based on names and patterns.** Add your own field names and
  phone formats with `redaction`, and never log personal data on purpose.
- **Screenshots and recordings are not masked automatically.** Black out
  sensitive areas, and watch a recording, before sharing, or set `capturesScreenshots: false`.
- **A debug build pointed at production shows production data**, and has
  no PIN unless you set `qaAccess`. Build it with
  `--dart-define=DEBUG_KIT=false` instead.
- **Edit and resend sends real requests** with the current sign-in.

Read [Security and masking](https://github.com/alishawnee/devscope/blob/main/doc/security.md) before using the kit in an
app that handles personal or payment data. Report a vulnerability through
a [private advisory](https://github.com/alishawnee/devscope/security/advisories/new),
not a public issue.

## Documentation

| Guide | What is in it |
| --- | --- |
| [Setup](https://github.com/alishawnee/devscope/blob/main/doc/setup.md) | go_router, the setup CLI, every configuration field, the `DevScope` API, environment and restart |
| [Custom tools](https://github.com/alishawnee/devscope/blob/main/doc/custom_tools.md) | Quick actions, your own modules, feature flags, storage, current user, clock, app version, start fresh, environment, deep links and notifications |
| [State tool](https://github.com/alishawnee/devscope/blob/main/doc/state.md) | Riverpod, Bloc, Provider, GetX, streams, `setState` |
| [Networking](https://github.com/alishawnee/devscope/blob/main/doc/networking.md) | Dio, other clients, edit and resend, network chaos |
| [Performance](https://github.com/alishawnee/devscope/blob/main/doc/performance.md) | A weak device, closed pages still in memory, images larger than shown |
| [Mocks](https://github.com/alishawnee/devscope/blob/main/doc/mocks.md) | Serving, importing, scenarios, encrypted APIs, CLI reference |
| [Mocks format](https://github.com/alishawnee/devscope/blob/main/doc/mocks_format.md) | Every field of the mock files |
| [Logging](https://github.com/alishawnee/devscope/blob/main/doc/logging.md) | Levels, sinks, colors, release logging, Talker |
| [Security and masking](https://github.com/alishawnee/devscope/blob/main/doc/security.md) | What is masked, guarantees and limits |
| [Release and QA builds](https://github.com/alishawnee/devscope/blob/main/doc/release_and_qa_builds.md) | The release check, QA builds, threat model |
| [Testing and DevTools](https://github.com/alishawnee/devscope/blob/main/doc/testing_and_devtools.md) | Testing your app with the kit, VM service extensions |
| [Troubleshooting](https://github.com/alishawnee/devscope/blob/main/doc/troubleshooting.md) | Common problems and questions |

## Limitations

- No WebSocket inspection.
- Only crashes are kept across restarts.
- On iOS 14 and later, a debug build does not start from the home screen
  without a debugger attached.

## Platform support

| Platform | Supported | Notes |
| --- | --- | --- |
| Android | Yes | Full support. |
| iOS | Yes | `permission_handler` reports a permission only when its macro is enabled in your `Podfile`. The share sheet is anchored to the share button on iPad. |
| Web | Yes | System values show "unknown"; crashes are kept in memory only. Where the browser cannot share files, shared files are downloaded. |
| Windows | Works, not listed | Shake to open needs an accelerometer; use the bug button. |
| macOS | Works, not listed | `permission_handler` does not support macOS: the Device tool shows permissions as "unknown". |
| Linux | Works, not listed | `permission_handler` does not support Linux: permissions show as "unknown". |

pub.dev lists the platforms every dependency declares: Android, iOS and
Web. The kit also runs on desktop with the degraded values above, but
desktop is not listed there.

The kit degrades gracefully: when a plugin is missing or fails, the
related value reads "unknown" instead of throwing, and shake to open stops
quietly when there is no accelerometer.

The kit works with `MaterialApp`, `CupertinoApp` or `WidgetsApp`, and with
any router that exposes a `NavigatorState` key (`Navigator`, go_router,
auto_route, GetX's `Get.key`).

## Versioning

devscope follows [semantic versioning](https://semver.org). While the
version is below 1.0.0, a minor release (0.x.0) may contain breaking
changes and a patch release (0.x.y) will not. Each release is listed in
[CHANGELOG.md](https://github.com/alishawnee/devscope/blob/main/CHANGELOG.md)
with any steps needed to update. Files written by the setup CLI are never
replaced on update; run it with `--force` only to start them over.

- Enums (`DebugNetworkFault`, `DevMockFault`, `DevMockUnmatchedKind`,
  `DebugModuleGroup`, `DevLogLevel`…) may gain values in a minor release:
  give a `switch` over them a `default` (or `_`) case.
- The re-exported `Talker`, `TalkerSettings`, `TalkerLog`, `LogLevel`,
  `TalkerRouteObserver` and `Permission` are talker_flutter's and
  permission_handler's own types, and follow those packages' versions.
- Members marked `@internal` (for example `DevMocks.engine`,
  `DevLogger.reset`) are the kit's own; an analyzer warns when an app
  uses them, and they may change in any release.

## Contributing

Bug reports, ideas and pull requests are welcome at
[github.com/alishawnee/devscope](https://github.com/alishawnee/devscope/issues).

```sh
flutter pub get
flutter analyze
dart format --set-exit-if-changed lib test bin example/lib example/test
flutter test
tool/check_lower_bounds.sh # tests against the lowest allowed dependency versions
```

Please add a test for each change and a line in `CHANGELOG.md`.

## License

MIT. See [LICENSE](https://github.com/alishawnee/devscope/blob/main/LICENSE).
