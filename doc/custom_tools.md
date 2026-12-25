# Quick actions, custom modules, feature flags, storage, current user, clock, app version, start fresh, environment and deep links

What you can add to the panel yourself.

- [Quick actions](#quick-actions)
- [Custom modules](#custom-modules)
- [Feature flags](#feature-flags)
- [Storage](#storage)
- [Current user](#current-user)
- [Clock](#clock)
- [App version](#app-version)
- [Start fresh](#start-fresh)
- [Environment](#environment)
- [Deep links and notifications](#deep-links-and-notifications)

## Quick actions

Quick actions are tiles at the top of the panel for things testers do
often:

```dart
DevScopeConfig(
  quickActions: (context, showActions) => showActions([
    DebugKitQuickAction(
      label: 'Sign in as test user',
      icon: Icons.login,
      accentColor: DkColors.toolGreen, // optional
      statusLabel: 'Staging', // optional badge
      onTap: (context) async {
        DevScope.close(); // land on the app, not the panel
        await auth.signInAsTestUser();
      },
    ),
  ]),
);
```

If the builder throws, a note takes the section's place and the tools stay.
While `onTap` runs, the tile shows a spinner. If it throws, the panel shows
that the action failed. `isEnabled: false` greys the tile out, and
`isBusy: true` shows the spinner.

To rebuild the tiles when your state changes, wrap them in your own
builder:

```dart
// ChangeNotifier, ValueNotifier, or a GetX controller with update()
quickActions: (context, showActions) => ListenableBuilder(
  listenable: session,
  builder: (context, _) => showActions([
    DebugKitQuickAction(
      label: 'Log out',
      icon: Icons.logout,
      isEnabled: session.isSignedIn,
      onTap: (context) => session.logOut(),
    ),
  ]),
),
// Riverpod: Consumer(builder: (context, ref, _) => showActions(...))
// Bloc:     BlocBuilder<SessionCubit, SessionState>(builder: (context, s) => showActions(...))
```

**Mock data.** The kit holds no mock data. Keep a switch in your app, flip
it from a quick action, call `DebugAppRestart.instance.restart()` (see
[Environment and restart](setup.md#environment-and-restart)), and set
`activeStateRows: () => {if (useMockData.value) 'Mock data': 'On'}` so
every bug report says the data was fake.

## Custom modules

A tool with its own page is a `DebugModule`, passed in `extraModules`:

```dart
class SessionDebugModule extends DebugModule {
  const SessionDebugModule();

  @override
  String get id => 'session';

  @override
  String get title => 'Session';

  @override
  IconData get icon => Icons.badge_outlined;

  @override
  DebugModuleGroup get group => DebugModuleGroup.inspect;

  @override
  Widget build(BuildContext context) => const SessionDebugScreen();
}
```

| Member | Default | Purpose |
| --- | --- | --- |
| `id`, `title`, `icon`, `build` | required | The tile and its page. `id` must be unique. |
| `group` | `DebugModuleGroup.inspect` | `inspect`, `simulate` (Test and simulate) or `screens`. |
| `accentColor` | the group's color | The tile's icon color. |
| `statusLabel` | `null` | A short live badge ("3", "On"). |
| `statusListenable` | `null` | Rebuilds the tile while the home is open. |
| `isAvailable` | `true` | Return `false` to hide the tile. |
| `init()`, `dispose()` | no-op | Called when the module registry is created and disposed. |

To match the panel's look, build the page with the kit's widgets (see
below). Keep what a module collects in memory and bounded, and mask
anything it shows or exports with
`SensitiveDataRedactor.standard.redactText`.

### Dk widgets for your own tools

The panel's own widgets are exported for app tools:

| Widget or type | Signature |
| --- | --- |
| `DkPanelPage` | `DkPanelPage({required Widget title, List<Widget>? actions, required Widget body})`: the page with its app bar; `title` is a widget (`const Text('Session')`). |
| `DkText` | `DkText(String text, {DkTextStyle style = DkTextStyle.body, DkTextColor? color, Color? customColor, int? maxLines, TextOverflow? overflow, TextAlign? textAlign})` |
| `DkTextStyle` | `titleLg`, `titleSm`, `body`, `bodyMedium`, `smallMedium`, `caption`, `label`, `code`. |
| `DkTextColor` | `primary`, `secondary`, `tertiary`, `warning`, `error`. |
| `DkButton` | `DkButton.primary` / `.secondary` / `.danger({required String text, required VoidCallback? onPressed, bool isFullWidth = false, bool isLoading = false, DkButtonSize size = DkButtonSize.medium, IconData? icon})` |
| `DkButtonSize` | `small`, `medium`, `large`. |
| `DkSpacing` | `space0_5` (2), `space1` (4), `space2` (8), `space3` (12), `space4` (16), `space6` (24), `space16` (64); `verticalSpaceSm` / `Md` / `Lg`, `horizontalSpaceSm` / `Md`, `verticalSpace(h)`, `horizontalSpace(w)`, `bottomSheetPadding`. |
| `DkColors` | `white`, `gray100`…`gray950`, `black`, `success`, `warning`, `error`, `info`, `accent`, and the tile accents `toolBlue`…`toolPeach`; `onColor(background)`. |
| `DkTheme` | `DkTheme.panel()`: the panel's dark `ThemeData`. |
| `DkBottomSheet` | `DkBottomSheet.show<T>({required BuildContext context, required Widget child, bool isScrollControlled = false})` |
| `DkToast` | `DkToast.showSuccess` / `showError` / `showInfo(BuildContext context, String message)` |
| `DebugChoiceChips<T>` | `DebugChoiceChips({required List<T> choices, required T selectedChoice, required String Function(T) labelOf, required ValueChanged<T> onSelected})` |
| `DebugConfirmSheet` | `DebugConfirmSheet({required String title, required String message, required String confirmLabel})`: pops `true` on confirm, `null` on cancel. |
| `DebugDarkModeWhileOpen` | A mixin for the page's `State`: the app is dark while the page is open, as on the built-in pages. |

The `SessionDebugScreen` of the module above, built with them:

```dart
class SessionDebugScreen extends StatefulWidget {
  const SessionDebugScreen({super.key});

  @override
  State<SessionDebugScreen> createState() => _SessionDebugScreenState();
}

class _SessionDebugScreenState extends State<SessionDebugScreen>
    with DebugDarkModeWhileOpen {
  String region = 'EU';

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const Text('Session'),
      body: ListView(
        padding: const EdgeInsets.all(DkSpacing.space4),
        children: [
          const DkText('Token', style: DkTextStyle.titleSm),
          DkSpacing.verticalSpaceSm,
          DkText(
            SensitiveDataRedactor.standard.redactText('Bearer abc.def.ghi'),
            style: DkTextStyle.code,
            color: DkTextColor.secondary,
          ),
          DkSpacing.verticalSpaceMd,
          DebugChoiceChips<String>(
            choices: const ['EU', 'US'],
            selectedChoice: region,
            labelOf: (choice) => choice,
            onSelected: (choice) => setState(() => region = choice),
          ),
          DkSpacing.verticalSpaceMd,
          DkButton.danger(
            text: 'Expire session',
            icon: Icons.timer_off_outlined,
            isFullWidth: true,
            onPressed: () async {
              final confirmed = await DkBottomSheet.show<bool>(
                context: context,
                child: const DebugConfirmSheet(
                  title: 'Expire the session?',
                  message: 'The next signed-in call gets a 401.',
                  confirmLabel: 'Expire',
                ),
              );
              if (confirmed != true) return;
              DebugNetworkChaos.instance.armSessionExpiry();
              if (context.mounted) DkToast.showSuccess(context, 'Armed');
            },
          ),
        ],
      ),
    );
  }
}
```

## Feature flags

Register flags and read them anywhere. The Feature flags tool overrides
them for the current run.

**Recommended:** register them once with
`DebugFeatureFlags.instance.register(...)` at the top of `main`, in every
build, as below; the app reads its flags in release too. Passing the same
list as `DevScopeConfig.featureFlags` is an alternative that registers
them too, but only where `configure` runs (usually debug and QA builds),
so it is kept for apps that call `configure` in every build. You need
one of the two, not both.

```dart
final appFeatureFlags = [
  DebugFeatureFlag(
    key: 'checkout.new_flow',
    title: 'New checkout',
    description: 'The one-page checkout', // optional
    defaultValue: false,
    readRemoteValue: () => remoteConfig.newCheckout, // optional, bool?
  ),
];

void main() {
  DebugFeatureFlags.instance.register(appFeatureFlags); // every build
  if (DebugKit.isEnabled) {
    DevScope.configure(DevScopeConfig()); // the tool reads the registry
  }
  runApp(const MyApp());
}

final isNewCheckoutOn = DebugFeatureFlags.instance.isEnabled('checkout.new_flow');
```

- Resolution order: override (debug and QA builds only), then remote
  value, then default. An unregistered key reads `false`.
- `resolve(key)` returns the value and its source.
- `setOverride(key, value)`, `clearOverride(key)` and `clearOverrides()`
  change overrides from code. `setOverride` throws for an unregistered key
  and does nothing when the kit is off.
- `DebugFeatureFlags` is a `ChangeNotifier`, so you can rebuild on changes.
- Overrides are in memory only. Bug reports list them.

Flags work in release builds; overrides do not. Do not use feature flags
to gate security checks.

## Storage

The Storage tool shows what the app keeps on the device: search it, open an
entry, change it or delete it. The kit depends on no storage library: give
it the functions that read and change the data. The tool is hidden until
you do.

```dart
// Hive keys are texts, or numbers in a box filled with `box.add`.
Object hiveKeyOf(String key) => box.containsKey(key) ? key : int.parse(key);

DevScopeConfig(
  storages: [
    // shared_preferences
    DebugStorage(
      name: 'Preferences',
      read: () async {
        final prefs = await SharedPreferences.getInstance();
        return {for (final key in prefs.getKeys()) key: prefs.get(key)};
      },
      write: (key, value) async {
        final prefs = await SharedPreferences.getInstance();
        await switch (value) {
          final bool value => prefs.setBool(key, value),
          final int value => prefs.setInt(key, value),
          final double value => prefs.setDouble(key, value),
          final List<String> value => prefs.setStringList(key, value),
          _ => prefs.setString(key, '$value'),
        };
      },
      remove: (key) async =>
          (await SharedPreferences.getInstance()).remove(key),
    ),
    // flutter_secure_storage: only the keys are shown
    DebugStorage(
      name: 'Secure storage',
      hidesValues: true,
      read: () => secureStorage.readAll(),
      remove: (key) => secureStorage.delete(key: key),
    ),
    // Hive
    DebugStorage(
      name: 'Settings box',
      read: () => box.toMap().map((key, value) => MapEntry('$key', value)),
      write: (key, value) => box.put(hiveKeyOf(key), value),
      remove: (key) => box.delete(hiveKeyOf(key)),
    ),
    // sqflite: one entry a row; always limit the rows
    DebugStorage(
      name: 'Orders table',
      read: () async => {
        for (final row in await db.query('orders', limit: 200))
          '${row['id']}': row,
      },
      remove: (key) => db.delete('orders', where: 'id = ?', whereArgs: [key]),
    ),
  ],
);
```

- Leave out `write` or `remove` to make a storage read-only. A change is
  made in the app's real data and stays after a restart.
- Texts, numbers, `true`/`false` and lists of texts can be changed, and
  `write` gets the type the entry had. Maps, rows and models are shown
  only.
- The tool gives your functions the key as text. If your store has other
  keys, turn it back, as `hiveKeyOf` does.
- Values are masked by their key and content, like a request body
  ([Security and masking](security.md)). A masked value is never written
  back: enter the whole new one. Use `hidesValues: true` where every value
  is a secret, whatever its key is named.
- Your app may hold a value in memory: after a change, restart it (or use
  [`DebugAppRestart`](setup.md#environment-and-restart)) to see the effect.
- Values never go into bug reports or logs.
- In a QA build the tool works behind the access gate too. Leave `write`
  and `remove` out there if testers must not change data:
  `write: DebugKit.isQaBuild ? null : save`.

## Current user

The Current user tool shows who is signed in and copies it in one tap, with
the device's model, the app's version, environment and system, to paste
into a ticket. Give it a function that returns the fields your testers need.
The kit knows nothing of your user model, so each app returns its own:

```dart
DevScopeConfig(
  currentUser: () {
    final user = session.user; // a Bloc, a provider, a service…
    if (user == null) return null; // "Not signed in"
    return {
      'userId': user.id,
      'accountType': user.accountType,
      'phone': user.phone, // ****4567
      'token': session.accessToken, // (redacted)
    };
  },
);
```

- An app without accounts leaves it out: the tool is then hidden.
- It may be `async`, and is called each time the tool opens or is reloaded.
  It has 10 seconds to answer.
- Fields are masked by their name and content, like a request body
  ([Security and masking](security.md)), on screen and in the copy. A bare
  `name` or `userId` stays readable.
- The model comes with a **Device ID** on iOS: Apple's id of the device for
  your company's apps, which changes once all of them are deleted. Android
  gives none. When your server knows the device by an id of its own, return
  that one too, under another name (`serverDeviceId`).
- The user and the device ID never go into bug reports or logs.

## Clock

Moves the app's time, to see a session, an offer or a code expire without
waiting, and without changing the phone's clock (which breaks HTTPS).

Dart has no way to change `DateTime.now()` itself, so the app reads its time
from the kit, and says so:

```dart
final isExpired = DebugClock.now().isAfter(session.expiresAt);

DevScopeConfig(usesDebugClock: true); // shows the tool
```

`DebugClock.now()` is safe in every build: in a release build it is always
`DateTime.now()`. An app that has its own clock changes that one place:

```dart
DateTime appNow() => DebugClock.now();
// package:clock: withClock(Clock(DebugClock.now), () => ...)
```

- Only what reads `DebugClock.now()` moves. The server, other packages, the
  mocks' `{{now}}`, the kit's logs and running timers stay on the real time:
  a token the server checks does not expire sooner.
- `DebugClock.instance` is a `Listenable`: listen to it to check again what
  may have expired when the tester moves the clock.
- From a quick action or a test: `DebugClock.instance.moveBy(...)`,
  `moveTo(...)`, `reset()`.
- It lives in memory only: closing the app goes back to the real time, a
  restart in place (`DebugAppRestart`) does not. A bug report says when the
  clock was moved.

## App version

Shows the app's "update the app" screens, forced or optional, without a
change on the server or an old build: the app takes itself for an old
version, so its own check finds an update in the server's real answer.

Hand the installed version over where the app compares it, and say so:

```dart
final info = await PackageInfo.fromPlatform();
final version = DebugAppVersion.of(info.version);
if (isOlder(version, than: config.minimumVersion)) showForcedUpdate();

DevScopeConfig(usesDebugAppVersion: true); // shows the tool
```

`DebugAppVersion.of()` is safe in every build: a release build always gets
the installed version.

- An app that compares build numbers hands that one over instead:
  `DebugAppVersion.of(info.buildNumber)`. Hand over one of the two, not both:
  each gets the version chosen in the tool.
- When the server itself refuses old versions, use it for the version header
  too.
- Call it in the check, not once in `main()`: with a `DebugAppRestartScope`
  the tool starts the app again, which builds the app anew but does not run
  `main()` again. Without one, the version counts from the app's next check,
  and an app that checks only when it opens never sees it: wrap it in the
  scope, or listen to `DebugAppVersion.instance` to check at once.
- To leave a forced update screen, open the panel over it, go back to the
  installed version, then restart the app: from the tool, or by closing it.
- It lives in memory only, so closing the app goes back to the installed
  version. The panel shows the installed one, and a bug report says which
  one the app was given.

## Start fresh

Erases the app's data on the device and starts the app again, to test the
first launch, onboarding or sign-in without reinstalling. It says what it
will erase and asks first.

It first empties every one of your `storages` that has a `remove`
([Storage](#storage)). Give it the rest in `clearAppData`:

```dart
DevScopeConfig(
  clearAppData: () async {
    await preferences.clear(); // SharedPreferences
    await secureStorage.deleteAll(); // flutter_secure_storage
    await database.deleteEverything(); // yours
    await FirebaseAuth.instance.signOut();
  },
);
```

- The tool is hidden when no storage has a `remove` and there is no
  `clearAppData`. To hide it anyway: `hiddenModuleIds: {'start-fresh'}`.
- Only what you give it is erased. The kit cannot find your data by itself,
  and what it does not know stays.
- Afterwards the app restarts in place if it is wrapped in
  [`DebugAppRestartScope`](setup.md#environment-and-restart). Objects made
  outside the scope's `builder` keep what they hold in memory. Without the
  scope, the tool has a button that closes the app: open it again.
- What fails is listed, with the reason in the Logs, and can be tried again.
- Nothing changes on the server, and permissions given to the app stay. The
  kit keeps its own crashes and mock choices
  (`DevScope.clearPersistedData()` deletes them).

## Environment

Switches the server the app talks to, without another build. Give the kit
the servers, and a function that makes the app use one:

```dart
const environments = [
  DebugKitEnvironmentInfo(name: 'dev', baseUrl: 'https://dev.example.com'),
  DebugKitEnvironmentInfo(name: 'staging', baseUrl: 'https://staging.example.com'),
  DebugKitEnvironmentInfo(
    name: 'production',
    baseUrl: 'https://api.example.com',
    isProduction: true,
  ),
];

/// The saved one, or the build's own (dev here) before any switch.
DebugKitEnvironmentInfo currentEnvironment() => environments.firstWhere(
  (environment) => environment.name == settings.serverName,
  orElse: () => environments.first,
);

DevScopeConfig(
  // The one in use now: the tool marks it by its name.
  environment: () {
    final current = currentEnvironment();
    return DebugKitEnvironmentInfo(
      name: current.name,
      baseUrl: current.baseUrl,
      isProduction: current.isProduction,
      // Said in bug reports.
      isSwitched: current != environments.first,
    );
  },
  environments: environments,
  switchEnvironment: (environment) async {
    await session.signOut(); // a sign-in belongs to one server
    await settings.saveServerName(environment.name);
  },
);
```

- The kit does not change your base URL: read the saved name where the app
  builds its HTTP client, and only when `DebugKit.isEnabled`, so a release
  build always uses its own server.
- After asking, the tool calls your function, then restarts the app in place
  if it is wrapped in
  [`DebugAppRestartScope`](setup.md#environment-and-restart). Build the HTTP
  client inside its `builder`, or it keeps the old server. Without the
  scope, the tool has a button that closes the app: open it again.
- **A QA build never switches to production**: not to one with
  `isProduction`, nor to a host in `productionHosts`. A debug build says it
  is production before switching, and Edit and resend never sends a call to
  one of them, also after switching away from it.
- If your function throws, nothing restarts, and the Logs say why. After 30
  seconds without an answer the tool says it cannot tell.
- [Start fresh](#start-fresh) erases the saved name too when it is kept with
  the data it erases: the app is then back on the build's own server.

## Deep links and notifications

The Deep links tool opens any link in the app, without a browser or a real
notification, and shows where it landed. Give it the handler your app
already has for links, so the tool tests the real path:

```dart
DevScopeConfig(
  openDeepLink: (link) => deepLinkHandler.handle(link),
  // Optional: shown as chips
  deepLinks: const {
    'Order': 'myapp://orders/5',
    'Reset password': 'https://example.com/reset?code=1234',
  },
  // Lets the tool say where the link landed
  currentRouteLocation: currentLocation,
);
```

With go_router and `https` links, the handler can be
`(link) => router.go('${link.path}?${link.query}')`. In `myapp://orders/5`,
`orders` is the host, not part of the path: put it back in yours.

- The panel closes first, so the tester sees the screen the link leads to.
  Open the tool again for the route the app was on one second later
  (`Stayed on …` when it did not move), or why it failed (the error is in
  Logs too).
- A link is a full one (`myapp://orders/5`) or an in-app path
  (`/orders/5`).

To see the push notifications too, hand each one to the kit, which depends
on no push library:

```dart
void recordNotification(RemoteMessage message, {bool isTapped = false}) =>
    DebugNotificationLog.instance.record(
      id: message.messageId,
      isTapped: isTapped,
      title: message.notification?.title,
      body: message.notification?.body,
      data: message.data,
    );

FirebaseMessaging.onMessage.listen(recordNotification);
FirebaseMessaging.onMessageOpenedApp.listen(
  (message) => recordNotification(message, isTapped: true),
);
final first = await FirebaseMessaging.instance.getInitialMessage();
if (first != null) recordNotification(first, isTapped: true);
```

- The last 50 are kept, in memory only, masked. Their texts never go on the
  Timeline or into bug reports.
- The link is found in the data by its name (`link`, `deep_link`,
  `action_url`, `click_action`, `route`, `url`…), in the maps and JSON texts
  inside it too; pass `link:` when yours has another one.
- With `id`, a message received and then tapped is one entry, marked as
  tapped.
- A message handled in the background runs in another isolate, which the
  panel cannot see: it is listed when the user taps it.
- `record` does nothing in release builds, so it needs no guard.

### Test notifications

**Send a test notification** in the same tool hands the app a notification
without a push server or a token: a title, a body and a payload (JSON),
received while the app is open or tapped. Give it to the code that handles
the real ones:

```dart
DevScopeConfig(
  onTestNotification: (notification) {
    // With neither text it is a silent one: data only
    final isSilent = notification.title == null && notification.body == null;
    final message = RemoteMessage(
      messageId: notification.id,
      notification: isSilent
          ? null
          : RemoteNotification(
              title: notification.title,
              body: notification.body,
            ),
      data: notification.data,
    );
    return notification.isTapped
        ? pushHandler.onTapped(message)
        : pushHandler.onReceived(message);
  },
  // Optional: shown as chips, with the payload your backend sends
  testNotifications: const {
    'Order shipped': DebugTestNotification(
      title: 'Order shipped',
      body: 'On its way',
      data: {'action_url': 'myapp://orders/5'},
      isTapped: true,
    ),
  },
);
```

- The panel closes first, so the tester sees what the app does. The
  notification is listed as `test`, with why the app could not handle it if
  its code throws (the error is in Logs too). Open the page again to send
  the same one, changed or not.
- It tests the app's code from the message on: not the push server, the
  permission, nor the notification the system draws. A banner shows only if
  your code for an open app shows one.
- The payload's values are texts, as Firebase delivers them: a map, a list or
  a number typed in the JSON reaches the app as text.
