# Logging

The kit has its own logger, `DevLogger`. Using it is optional: an app that
never calls it pays nothing, and nothing else in the kit needs it. It is
built on the kit's Talker, so its lines show in the Logs tool, but your
code does not touch Talker.

- **Tagged and filtered.** Each logger has a tag (`payments`,
  `payments.card`); levels and filters can be set per tag.
- **Masked before every output.** The message, error, stack trace, fields
  and tag go through `SensitiveDataRedactor` before any sink sees them.
- **Debug by default, release by opt-in.** Debug builds log to the Logs
  tool. Profile and release builds log nothing, unless you add a sink
  with `runsInRelease: true`. The panel stays compiled out either way.

## Quick start

```dart
import 'package:devscope/dev_logger.dart'; // or devscope.dart

const log = DevLogger('payments');

Future<void> pay(Payment payment) async {
  log.info(
    'Paying',
    fields: {'amount': payment.amount, 'iban': payment.iban},
  );
  try {
    await api.pay(payment);
  } catch (error, stackTrace) {
    log.error('Payment failed', error: error, stackTrace: stackTrace);
  }
  // A function is called only when the line is logged.
  log.debug(() => 'Cart: ${cart.describe()}');
}
```

- Levels, least to most important: `verbose`, `debug`, `info`, `warning`,
  `error`, `critical`. Also `log(level, message)`.
- `log.child('card')` logs as `payments.card`. `DevLogger.root` has no tag.
- `fields` are logged as JSON, masked by name (`pin`, `token`: replaced;
  `phone`, `iban`: last four characters kept) and by value.
- `error` and `critical` lines also show in the Errors tool.
- `package:devscope/dev_logger.dart` exports the logger alone. It does
  not import the panel's screens, tools or interceptors.

## Configuration

`DevLogger` works without any setup. **Recommended:** to change it, call
`DevLogger.configure` at the top of `main`, outside the
`DebugKit.isEnabled` guard, so the same settings apply in every build.
Passing `logger:` to `DevScopeConfig` is an alternative: it is applied
whenever `DevScope.configure` runs, so usually only in debug and QA
builds.

```dart
DevLogger.configure(
  DevLoggerConfig(
    minLevel: DevLogLevel.info,
    levels: {
      'network': DevLogLevel.warning,
      'network.auth': DevLogLevel.debug,
    },
    disabledTags: {'analytics'},
    dedupeWindow: const Duration(seconds: 2),
    maxRecordsPerSecond: 50,
  ),
);
```

| Setting | Default | Purpose |
| --- | --- | --- |
| `minLevel` | `debug` in debug builds, `warning` in profile and release | The least important level logged. |
| `levels` | `{}` | A level per tag, for that tag and the tags below it. The longest matching tag wins. |
| `enabledTags` | `{}` (all) | When not empty, only these tags and the tags below them are logged. |
| `disabledTags` | `{}` | Tags never logged. |
| `sinks` | the Logs tool (`DevPanelSink`) | Where records go. See below. |
| `redactor` | `SensitiveDataRedactor.standard` | Masks every record. Includes your `redaction` rules. |
| `dedupeWindow` | `null` (off) | Identical lines (same tag, level and message) within this time are sent once, followed by one line with the repeat count. Lines with an error or a stack trace are never collapsed. The count line carries no fields. |
| `maxRecordsPerSecond` | `null` (no limit) | Lines below `error` over the limit are dropped and counted. The count is reported once, as a `dev_logger` warning. `error` and `critical` lines are never limited. |
| `includeCallerTag` | `false` | Adds the file and line that logged (`DevLogRecord.caller`). It reads the stack trace for each line, so it is slow. Null in builds with `--obfuscate` or `--split-debug-info`. |

Tags match the tags below them: `network` also matches `network.http`,
but not `networking`.

The settings are per isolate. A background isolate (`compute`,
`Isolate.run`) starts with the defaults, so in release builds its lines go
nowhere unless it calls `DevLogger.configure` too.

A log call made while a line is being built or sent is dropped, so nothing
can loop. This covers calls from a sink, from a message function, and from
a field's or error's `toString()`. A `DevLogger.configure` call from a sink
takes effect once the current line is sent.

## Sinks

A sink is an output. Every sink receives a `DevLogRecord`: an immutable,
already masked record with `time`, `level`, `tag`, `maskedMessage`,
`maskedError`, `errorType`, `maskedStackTrace`, `maskedFields`, `sequence`,
`repeats` and `caller`. It also has `toText()`, `toJson()` and
`toStackTrace()`.

| Sink | Runs in release | What it does |
| --- | --- | --- |
| `DevPanelSink()` | never | Writes to `DevScope.talker`, so lines show in the Logs tool. The tag is the title and the level sets the Talker level. The Talker also prints them to the console. It does nothing when the panel is off. Default when the panel is compiled in. |
| `DevConsoleSink()` | opt-in | Prints with `debugPrint`: `[INFO] 12:04:31.250 payments: Paying {"amount":25}`. Options: `usesColors` (off on iOS, macOS and the web), `colors` (see [Colors](#colors)), `prettyFields`, `maxLineLength`. Default in a debug build with `DEBUG_KIT=false`. |
| `DevCallbackSink(onRecord)` | opt-in | Calls your function: crash reporters, backends, tests. |

Each sink also has a `minLevel`. Write your own by extending `DevLogSink`.
Its `write` should return quickly. A sink that throws is skipped for that
record and reported once, in debug builds. The error never reaches the code
that logged. `await DevLogger.flush()` sends held-back counts and calls
every sink's `flush()`.

Setting `sinks` replaces the defaults. Keep the Logs tool in the list if
you still want lines there. In a debug build with `DEBUG_KIT=false`, a
`DevPanelSink` writes nothing, so use this to print to the console there:

```dart
DebugKit.isEnabled ? const DevPanelSink() : const DevConsoleSink(),
```

## Colors

Lines are colored by level, as Talker colors them: info blue (cyan in the
console), warnings orange, errors red. Three tags mark HTTP traffic and
take Talker's HTTP colors, requests pink, responses green and failures red:

```dart
const DevLogger(DevHttpLogTags.request).info('POST /v1/orders');
const DevLogger(DevHttpLogTags.response).info('201 /v1/orders');
const DevLogger(DevHttpLogTags.error).error('500 /v1/orders');
```

Change any color with `DevLoggerConfig.colors`. The same colors apply in
the Logs tool and in the console:

```dart
DevScopeConfig(
  logger: DevLoggerConfig(
    colors: DevLogColors(
      // By level.
      levels: {DevLogLevel.info: DevLogColor.teal},
      // By tag, and the tags below it: 'payments' colors 'payments.card'.
      tags: {
        'payments': DevLogColor.green,
        'auth': DevLogColor.purple,
        DevHttpLogTags.request: DevLogColor.blue,
      },
      // Lines the app writes to Talker itself: Bloc and Riverpod
      // observers, routes, talker.info(...), or your own keys.
      talkerKeys: {TalkerKey.route: DevLogColor.yellow},
    ),
  ),
)
```

| Setting | Default | What it does |
| --- | --- | --- |
| `levels` | none | A color per `DevLogLevel`. A level it does not name keeps its standard color (`DevLogColors.standardLevelColors`). |
| `tags` | none | A color per tag, for that tag and the tags below it. The longest matching tag wins. The `DevHttpLogTags` tags take theirs at every level. |
| `talkerKeys` | none | A color per Talker key (`TalkerKey.route`, `TalkerKey.blocEvent`, or your own), for Talker lines that do not come from `DevLogger`. |
| `levelColorsFrom` | `DevLogLevel.warning` | From this level up, a line keeps its level's color even when `tags` names its tag, so warnings and errors still stand out. `null` lets the tag color win at every level. |

A color is a `DevLogColor`: a preset (`red`, `darkRed`, `orange`, `yellow`,
`green`, `teal`, `cyan`, `blue`, `purple`, `pink`, `gray`, `lightGray`,
`white`), `DevLogColor(0xFF00BFA5)`, `DevLogColor.rgb(0, 191, 165)` or
`DevLogColor.fromColor(Colors.teal)`. The console prints the nearest of its
256 colors; pass `ansi: '\x1B[36m'` to choose the exact code.

A `DevConsoleSink(colors: ...)` uses its own colors instead of the logger's.
`DevConsoleSink` uses no colors on iOS, macOS and the web, whose consoles may
print the codes as text; `DevConsoleSink(usesColors: true)` forces them on. The
kit's own Talker leaves them out on iOS only.

In the Logs tool, a line colored by its tag has the Talker key
`dev.tag.<tag>` (`dev.tag.payments`) instead of its level's key; its level
and title stay the same. Talker keeps its key colors in one map shared by
every Talker, so `talkerKeys` holds for every Talker of the app.

## Logging in release builds

In profile and release builds only sinks with `runsInRelease: true` get
records. Without one, every log call returns at once and a message function
is never called. Configure the logger outside your `DebugKit.isEnabled`
guard. In release, `DevScope.configure` does not set your `redaction`
rules, so set them yourself with `SensitiveDataRedactor.configureAppRules`.
In debug builds `DevScope.configure` adds `DevScopeConfig.redaction` to
those rules; it never drops them (field names are merged, and the phone
formats are replaced only when `redaction:` sets some):

```dart
void main() {
  SensitiveDataRedactor.configureAppRules(extraSecretKeys: {'merchantPin'});
  DevLogger.configure(
    DevLoggerConfig(
      sinks: [
        // The Logs tool in debug builds; never runs in release.
        DebugKit.isEnabled ? const DevPanelSink() : const DevConsoleSink(),
        DevCallbackSink(
          (record) {
            // Crashlytics, without adding it to the kit:
            // FirebaseCrashlytics.instance.log(record.toString());
            // if (record.level.isAtLeast(DevLogLevel.error)) {
            //   FirebaseCrashlytics.instance.recordError(
            //     record.maskedError ?? record.maskedMessage,
            //     record.toStackTrace(),
            //     reason: record.toText(includesStackTrace: false),
            //   );
            // }
          },
          minLevel: DevLogLevel.info,
          runsInRelease: true,
        ),
      ],
    ),
  );
  if (DebugKit.isEnabled) DevScope.configure(DevScopeConfig(/* ... */));
  runApp(const App());
}
```

The default `minLevel` in release is `warning`. Set `minLevel: DevLogLevel.info`
to also send `info` lines, as above. A crash reporter receives only masked
text. It gets the error as text, not the original object.

## Already using Talker

Nothing changes. `DevScopeConfig.talker` and `DevScope.talker` work as
before, and `DevPanelSink` writes to that same Talker. The kit exports the
Talker types its API uses (`Talker`, `TalkerSettings`, `TalkerLog`,
`LogLevel`, `TalkerRouteObserver`), so you do not need to depend on
`talker_flutter` for them. For `TalkerFlutter.init()` or a custom
`TalkerLogger`, depend on `talker_flutter` yourself.

**You already use Talker.** Pass yours, and keep logging as before:

```dart
final talker = Talker(settings: TalkerSettings());
DevScopeConfig(talker: talker);
```

**You use another logger.** Forward its output to `DevLogger`, for
`package:logger` from a custom `LogOutput`. Or forward it to
`DevScope.talker.log(message, logLevel: LogLevel.info)`, guarded by
`DebugKit.isEnabled`.

Notes:

- The Logs tool shows a masked copy of your Talker's history, and copies
  and shares masked text. Each line is masked when it is first shown or
  searched, and a line over 256K characters keeps only its masked start.
  Your Talker's history itself is not changed, except that the tool's
  Clean history action empties it too.
- Lines you write to Talker directly are masked only in the Logs tool.
  Your Talker's own console output and observers see them raw. `DevLogger`
  masks before anything sees a line.
- When the kit is off (always in release builds), `DevScope.talker` is a
  switched-off Talker that keeps and prints nothing. Still guard direct
  Talker calls with `DebugKit.isEnabled`, so the compiler can drop them.
- Configure first. Lines written before `DevScope.configure` go to a
  default Talker and are not in the Logs tool. This includes `DevLogger`
  lines.
- `print` and `dart:developer` `log()` never reach the Logs tool.
