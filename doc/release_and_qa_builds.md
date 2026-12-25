# Release and QA builds

How the kit stays out of release builds, and how to build one for testers that keeps it.

- [Release-build guarantee and CI check](#release-build-guarantee-and-ci-check)
- [QA builds (TestFlight, App Distribution)](#qa-builds-testflight-app-distribution)

## Release-build guarantee and CI check

`DebugKit.isEnabled` is a compile-time constant:

```dart
static const bool isEnabled =
    (kDebugMode && bool.fromEnvironment('DEBUG_KIT', defaultValue: true)) ||
    isQaBuild;

// false unless the build passes --dart-define=DEVSCOPE_QA_BUILD=true
static const bool isQaBuild =
    !kDebugMode &&
    bool.fromEnvironment('DEBUG_KIT', defaultValue: true) &&
    bool.fromEnvironment('DEVSCOPE_QA_BUILD');
```

- **Profile and release builds:** `false`, unless you build an opt-in
  [QA build](#qa-builds-testflight-app-distribution). Without that define
  (the default, and every store build) the compiler removes the panel,
  recorders, interceptors, crash recorder and VM service extensions.
  Nothing at run time can turn them back on.
- **Debug builds:** `true`, unless built with `--dart-define=DEBUG_KIT=false`.
- **Always on:** `DebugFeatureFlags.register` and flag reads, so your app
  can read its flags in release.
- **On when you use it:** `DevLogger`. In profile and release builds it
  sends lines only to sinks with `runsInRelease: true`. There are none by
  default. Its path to the Logs tool sits behind the constant
  `DebugKit.isEnabled`, so the compiler removes it. Verify this on your
  own release build with `tool/check_release_excludes_debug_kit.sh`
  (below). The script also looks for the logger's Logs tool line class.

- **Mocks:** the engine, the interceptor and a `DevMockSource.generated`
  map are removed when the mock config is built only behind
  `DebugKit.isEnabled`. Mock files bundled as Flutter **assets ship in
  every build**; prefer the generated map. See [Mocks](mocks.md#mocks).

Guard your own debug code (mock data, custom modules) with
`DebugKit.isEnabled` too, so it is removed as well.

The kit's plugins are normal dependencies, so their **native code still
ships in release builds**, even though the kit's Dart code is removed.

**CI check.** The package ships `tool/check_release_excludes_debug_kit.sh`
(also in the
[repository](https://github.com/alishawnee/devscope/tree/main/tool)).
Copy it into your repository and run it on the release artifact: an
`.apk`, `.aab` or `.ipa`. It fails if any kit class or marker is still
present.

```sh
flutter build apk --release
tool/check_release_excludes_debug_kit.sh \
  build/app/outputs/flutter-apk/app-release.apk \
  SplashScreen \
  SessionDebugScreen
```

- Argument 2 is a class every build keeps. Finding it proves class names
  are readable, so the kit's class names are checked too.
- Further arguments are your own debug classes to look for.
- The script always checks text that only the kit's code holds, so it
  also works on `--obfuscate` builds, where class names are not readable.
- It also looks for the mocks (`DevMockInterceptor`, `DevMockEngine` and
  their messages), and for `devscope mock data`, the first entry
  `mock export dart` writes in `devGeneratedMocks`: finding it means your
  generated mock data shipped.
- It fails, with its own message, on `devscope QA build`
  (`DebugKit.qaBuildMarker`), the text only a
  [QA build](#qa-builds-testflight-app-distribution) holds. Run it
  **without** `--expect-qa` on every artifact you upload to a store.

## QA builds (TestFlight, App Distribution)

Testers install release builds, where the panel is compiled out. A QA
build is a release (or profile) build that keeps the panel on purpose,
for internal testing only. It is opt-in at compile time: a build without
the define below is exactly the release build described above.

**Never upload a QA build to the App Store or Google Play** (or their
public test tracks). Keep one pipeline for QA builds and another for
store builds.

### What a QA build needs

| Define | Required | Meaning |
| --- | --- | --- |
| `DEVSCOPE_QA_BUILD=true` | yes | Makes the build a QA build (`DebugKit.isQaBuild`). `DEBUG_KIT=false` still turns everything off. |
| `DEVSCOPE_QA_EXPIRES=YYYY-MM-DD` | yes | The last day the panel works (local time). Missing, not a real date, or past: the panel is inert. |
| `DEVSCOPE_QA_MAX_DAYS=n` | no | How far ahead the expiry may be: 60 days by default, 90 at most. A later expiry keeps the panel inert until it is that close. |

And in the app, `DevScopeConfig.qaAccess` (**required** in a QA build):

```dart
if (DebugKit.isEnabled) {
  DevScope.configure(
    DevScopeConfig(
      talker: talker,
      environment: () => DebugKitEnvironmentInfo(
        name: env.name,
        baseUrl: env.baseUrl,
        isProduction: env.isProduction,
      ),
      qaAccess: DevScopeQaAccess.pin(
        // The SHA-256 of the PIN, from a CI secret. Never the PIN itself.
        const String.fromEnvironment('DEVSCOPE_QA_PIN_SHA256'),
        productionHosts: {'api.example.com'},
      ),
    ),
  );
}
```

Or your own check, for biometrics (`local_auth`) or SSO:

```dart
qaAccess: DevScopeQaAccess.callback(
  (context) => auth.authenticate(localizedReason: 'Open the debug panel'),
),
```

Make the hash once, outside the app:

```sh
printf %s 'a long QA passphrase' | shasum -a 256
```

### Build commands

```sh
# iOS, for TestFlight (internal testers only)
flutter build ipa --release \
  --dart-define=DEVSCOPE_QA_BUILD=true \
  --dart-define=DEVSCOPE_QA_EXPIRES=2027-02-28 \
  --dart-define=DEVSCOPE_QA_PIN_SHA256=$QA_PIN_SHA256

# Android, for Firebase App Distribution
flutter build apk --release \
  --dart-define=DEVSCOPE_QA_BUILD=true \
  --dart-define=DEVSCOPE_QA_EXPIRES=2027-02-28 \
  --dart-define=DEVSCOPE_QA_PIN_SHA256=$QA_PIN_SHA256

# Check it IS a QA build (and has no VM service extensions)
tool/check_release_excludes_debug_kit.sh --expect-qa \
  build/app/outputs/flutter-apk/app-release.apk SplashScreen
```

In CI, compute the expiry, for example 30 days ahead:
`QA_EXPIRES=$(date -v+30d +%F)` on macOS, `$(date -d '+30 days' +%F)`
on Linux.

### What changes in a QA build

- **Inert without its expiry or its gate.** With no valid expiry, or no
  `qaAccess`, `configure` starts nothing, the bug button is hidden and the
  panel does not open; one warning in the log says why. Past the expiry
  day the running app stops the kit too.
- **The gate asks first.** Every way in (the bug button, a shake,
  `DevScope.open`, a `DebugHomeScreen` the app pushes itself) asks for
  the PIN or your check. The unlocked state is in memory only: it locks
  again after `lockAfter` (5 minutes by default) with the panel closed or
  the app in the background (a panel left open is then closed), and on
  every restart. After `freeAttempts` (3) wrong PINs each try waits 30
  seconds, doubling up to 15 minutes. The PIN is compared by SHA-256 in
  constant time.
- **Never against production.** The panel refuses to open, and says why,
  while `environment().isProduction` is true or the base URL's host is
  one of `productionHosts` (or a subdomain of one). The Environment tool
  does not switch to those either.
- **Always labelled.** The bug button carries a `QA` badge and the home a
  `QA BUILD · expires <date>` banner.
- **Safer defaults.** Shake to open is off (turn it on with
  `opensOnShake: true` on `DevScopeQaAccess`, still behind the gate),
  Edit and resend is off, `DevMockSource.url` refuses `http://`, and the VM service
  extensions are left out of the build (a profile build keeps the VM
  service). Masking is unchanged.
- **No debug-build tools.** The widget inspector, layout bounds, repaint
  rainbow and oversized images are left out of UI and accessibility:
  Flutter has them in debug builds only.
- **Everything else behind `DebugKit.isEnabled` is in the build**: your
  own debug modules and quick actions, flag overrides, network chaos,
  mocks (`DevMockSource.generated`), and `DevLogger`'s default panel sink.
  Review what your app guards with `DebugKit.isEnabled`; anything that
  must stay out of QA builds needs `!DebugKit.isQaBuild` as well.
- **The Storage tool can change the app's data.** With `storages` set, a
  tester past the gate can change and delete what the app keeps on the
  device, and the change stays after a restart. For a read-only tool in QA
  builds, pass `null` there:
  `write: DebugKit.isQaBuild ? null : save`, and the same for `remove`
  (see [Storage](custom_tools.md#storage)). The Start fresh tool erases
  those storages and calls `clearAppData`; hide it with
  `hiddenModuleIds: {'start-fresh'}`.

### CI rule

- The **store pipeline** never passes `DEVSCOPE_QA_BUILD` (fail the
  job if the build command or environment contains it) and runs
  `tool/check_release_excludes_debug_kit.sh` **without** `--expect-qa` on
  the exact `.ipa`, `.aab` or `.apk` it uploads. A QA build fails that
  check (`devscope QA build` is found).
- The **QA pipeline** runs the check **with** `--expect-qa`, which fails
  when the QA text is missing or the VM service extensions are present.
- Use a different bundle id or flavor for QA builds where you can, so a
  QA build cannot be uploaded as the store app by mistake.

### Threat model

What it protects against:

- **A lost or shared tester device:** the gate keeps a passer-by out of
  the panel, and it locks itself after a few minutes away.
- **A QA build that leaks** (a forwarded link, an old device): the panel
  stops at the expiry date, at most 90 days after the build.
- **Testing against production by mistake:** the panel does not open
  there.
- **A QA build reaching a store:** the release check fails on it.

What it does not protect against:

- **Anyone with the binary.** The PIN is a speed bump: the binary can be
  patched to skip the gate or the expiry, and a short PIN can be
  brute-forced offline from its hash. Use a long passphrase or your own
  check, and treat every QA build as readable by whoever holds it.
- **The device clock.** The expiry and the auto-lock read the device's
  time; a tester can turn the clock back.
- **What the build contains.** Everything behind `DebugKit.isEnabled` is
  in the binary, test endpoints and mock data included. Never put real
  secrets or production credentials in QA builds.
- **The backends a QA build talks to.** Point QA builds at test backends;
  `productionHosts` is a safety net, not a substitute.
