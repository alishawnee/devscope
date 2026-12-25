# Mocks

Mocks answer the app's API calls from files you keep in your repository,
so the app can run before the backend is ready, offline, or in states that
are hard to reach (a locked account, an empty list, a slow report). One
folder of mock files, written once, is served three ways:

1. **In the app**: a Dio interceptor answers from the mocks; a call a
   mock answers never leaves the device. Testers turn it on, pick a scenario and force
   answers from the **Mocks** tool (Test and simulate).
2. **`mock serve`**: a local mock server in pure Dart, with hot reload,
   for any client (Postman, Bruno, curl, another app, the web).
3. **WireMock in Docker**: the same mocks exported to
   [WireMock](https://wiremock.org) and started with `mock start`.

Importers turn Bruno, Postman, OpenAPI, WireMock and recorded traffic into mocks,
and replace real-looking personal data with fake values. Everything is
optional: an app that sets no mocks has no Mocks tool and no mock
interceptor.

The full file format is in
[mocks_format.md](mocks_format.md).

## Quick start (5 commands)

The example app ships a fake shop API in
[example/mocks](https://github.com/alishawnee/devscope/tree/main/example/mocks).
From a clone of the package:

```sh
cd example && flutter pub get
dart run devscope:mock validate          # checks example/mocks
dart run devscope:mock serve             # http://127.0.0.1:8080
curl http://127.0.0.1:8080/v1/products/42    # in a second terminal
dart run devscope:mock scenario slow_network
```

Then stop `serve` (Ctrl-C) and run `dart run devscope:mock start` for
the same mocks in WireMock (Docker), or run the example app, open the
panel, turn on **Mocks** and tap **List products (mockable)**.

In your own app, `dart run devscope:mock init` creates `mocks/` with
an example endpoint and scenario.

## The format in one minute

```
mocks/
├── dev_mocks.yaml             settings
├── endpoints/**/*.yaml       one endpoint per file (JSON works too)
├── bodies/                   large bodies: every bodyFile is here
└── scenarios/*.yaml          presets testers pick
```

Only these files are mocks: other files in the folder (a README, notes)
are never read, served on `/__dev/mocks` or exported.

```yaml
# mocks/dev_mocks.yaml
version: 1
name: Shop API
defaults: {status: 200, delay: {min: 50ms, max: 150ms}}
unmatched: passthrough    # in the app, calls without a mock reach the API
fake:
  phone: "964-7700000001"
```

```yaml
# mocks/endpoints/auth/otp_verify.yaml (id: auth.otp_verify)
request:
  method: POST
  path: /v1/auth/otp/verify
state: otp_attempts
responses:
  - name: blocked             # the first response whose `when` holds answers
    status: 429
    when: {state: {otp_attempts: {greaterThan: 2}}}
    body: {error: too_many_attempts}
  - name: ok
    when: {body: {otp: "000000"}}
    body:
      accessToken: "fake-{{uuid}}"
      user: {phone: "{{fake.phone}}"}
    setState: reset
  - name: wrong_code
    status: 401
    body: {error: wrong_otp, attempts: "{{json state.otp_attempts}}"}
    setState: increment
```

Paths take `{id}` parameters or a `pathPattern`; `when` matches query,
headers, path parameters, the JSON or form body and state; templates
give times, UUIDs, request values and fake values;
`response_order: sequence` answers in turn (polling); `fault:` gives a
timeout, a dropped connection or an empty answer.

## In the app

Export the mocks to a Dart file, then give them to the kit **inside
`if (DebugKit.isEnabled)`**. The order against building Dio does not
matter: `dioInterceptors()` always holds the mock interceptor.

```sh
dart run devscope:mock export dart    # writes lib/debug/dev_mocks.g.dart
```

```dart
import 'debug/dev_mocks.g.dart';

void main() {
  if (DebugKit.isEnabled) {
    DevScope.configure(
      DevScopeConfig(
        mocks: const DevMockConfig(
          source: DevMockSource.generated(devGeneratedMocks),
        ),
      ),
    );
  }
  // Capture, chaos and mocks; does nothing when the kit is off.
  DevScope.addDioInterceptors(dio);
  runApp(const MyApp());
}
```

**The generated file.** `mock export dart` writes one constant,
`const Map<String, String> devGeneratedMocks`: each key is a path inside
the mocks folder (`dev_mocks.yaml`, `endpoints/auth/login.yaml`,
`bodies/order.json`) and each value that file's text. The first entry is
the release-check sentinel (`'__dev_mocks_sentinel__': 'devscope mock
data'`), which the loader skips. `DevMockSource.map` takes a map of the
same shape, for files you build yourself (tests).

**Release safety.** `DebugKit.isEnabled` is a constant `false` in release
builds (but [QA builds](release_and_qa_builds.md#qa-builds-testflight-app-distribution)), so the
compiler drops `devGeneratedMocks` only when nothing outside that check
refers to it:

```dart
// Wrong: built outside the check, so the mocks ship in release.
final mocks = DevMockConfig(source: DevMockSource.generated(devGeneratedMocks));
if (DebugKit.isEnabled) {
  DevScope.configure(DevScopeConfig(mocks: mocks));
}

// Right: built only where the kit is on.
if (DebugKit.isEnabled) {
  DevScope.configure(
    DevScopeConfig(
      mocks: const DevMockConfig(
        source: DevMockSource.generated(devGeneratedMocks),
      ),
    ),
  );
}
```

The same holds for a conditional expression:
`mocks: DebugKit.isEnabled ? const DevMockConfig(...) : null`.

The [CI check](release_and_qa_builds.md#release-build-guarantee-and-ci-check) script fails when
the mock engine or interceptor is in a release build, and when the mock
data itself is: `mock export dart` writes
`'__dev_mocks_sentinel__': 'devscope mock data'` as the first entry of
`devGeneratedMocks` (the loader skips it; `DevMockSet.sentinelKey` and
`DevMockSet.sentinelValue`), and the script looks for the text
`devscope mock data`. Run the script on every release build in CI.

`DevScope.addDioInterceptors(dio)` (and the setup CLI's
`addDevScopeInterceptors(dio)`) adds every interceptor in this order. Without the panel's config, call
`DevMocks.instance.configure(DevMockConfig(...))` yourself, before or after
building `Dio`; an app that wires `Dio` by hand adds
`DevMocks.dioInterceptor()` last.

**Start-up.** A request made while the mocks are still being read waits
for them, at most `DevMockConfig.readyTimeout` (5 seconds by default),
when they may be on (switched on, or `persistSelection` has a kept choice
to read), so the first calls are not sent to the real API while later
ones are mocked. Past the timeout the request goes on as the switch is
then, usually to the real API. With `DevMockConfig(unmatched:
DevMockUnmatched.error())` it never leaves the device: while the mocks are
not read, or when they cannot be, it is answered 500 (`dev_mock_not_read`).
An `unmatched: error` written only in `dev_mocks.yaml` is not known until
the file is read.

The interceptor order is **capture → your interceptors → chaos → mocks**:

- Every mocked call is in the Network inspector, with a
  `MOCK <endpoint> › <response>` badge (`MOCK unmatched (404)` for
  `unmatched: error`). Your interceptors' `onResponse` and `onError` see a
  mock answer as they see the server's.
- Network chaos wins: an offline or 500 rule applies with mocks on, and
  its delay adds to the mock's.
- The mocks see the request as the server would: signed, with your
  headers, encrypted (see [Encrypted APIs](#encrypted-apis)).
- An answer outside 2xx fails as Dio would (`validateStatus`); `timeout`
  fails as a connection timeout, `offline` and `connectionReset` as a
  connection error. Paths are matched, not hosts.
- A mock delay honours the request's `cancelToken` (it fails at once as
  `DioExceptionType.cancel`) and its `receiveTimeout` (a longer delay
  fails as `DioExceptionType.receiveTimeout` once it passes).
- When `DevMockTransform.decodeRequest` or `encodeResponse` throws and
  `unmatched` is `error`, the call is answered 500
  `{"error": "dev_mock_transform_failed", ...}`; with `passthrough` it goes
  on to the network.
- For `ResponseType.json`, a text body with a JSON content type is
  decoded, as Dio does. Ask for text with `get<String>`: Dio itself
  turns `ResponseType.plain` into `json` when the type argument is
  neither `String` nor `dynamic`.

**`DevMockConfig`**

| Field | Default | Purpose |
| --- | --- | --- |
| `source` | required | Where the files come from (below). |
| `enabledByDefault` | `false` | Whether mocks answer from the start. Off: the app talks to its API until a tester turns Mocks on. |
| `unmatched` | from `dev_mocks.yaml` | `DevMockUnmatched.passthrough()` or `.error()` (404) for calls no mock answers. |
| `initialScenario` | `null` | A scenario (id or name) to start with. |
| `persistSelection` | `false` | Keeps the switch, scenario and forced answers across restarts, in `devscope_mocks.json` in the app's support folder (memory only on the web). State is never kept. |
| `transform` | `null` | The app's own encoding; see [Encrypted APIs](#encrypted-apis). |
| `checksPrivacy` | `true` | Lists real-looking personal data in the Mocks tool's issues. |
| `readyTimeout` | 5 seconds | How long a request made at start-up waits for the mocks to be read, when they may be on. |

**Sources**

| Source | Use it for | In release builds |
| --- | --- | --- |
| `DevMockSource.generated(devGeneratedMocks)` | **Recommended.** The const map from `mock export dart`. Run the export again after editing the mocks. | Dropped, when built only behind `DebugKit.isEnabled`. |
| `DevMockSource.assets('mocks/')` | The folder as Flutter assets: no export step. List the folder **and each sub-folder** (`mocks/endpoints/auth/`, `mocks/bodies/`…) under `assets:` in `pubspec.yaml`. | **Shipped**: assets are in every build unless your build system bundles them for a debug flavor only. |
| `DevMockSource.url('http://192.168.1.20:8080/__dev/mocks', headers: {...})` | The files of a running `mock serve`: edit on your computer, then tap **Read the mocks again** in the Mocks tool; no rebuild. | Nothing, when built only behind `DebugKit.isEnabled`. |
| `DevMockSource.map({...})` | Files your code or tests build. | As your code. |

For the `url` source, run `mock serve --host 0.0.0.0` so the phone can
reach your computer (an Android emulator reaches it at `10.0.2.2`, an iOS
simulator at `127.0.0.1`). On an address other than this computer's own,
`serve` makes up an admin token and prints it; every `/__dev/` call,
`GET /__dev/mocks` included, must send it as `X-Dev-Admin-Token`:

```dart
DevMockSource.url(
  'http://192.168.1.20:8080/__dev/mocks',
  headers: const {
    'X-Dev-Admin-Token': String.fromEnvironment('DEV_MOCKS_TOKEN'),
  },
)
```

Pass a fixed token with `mock serve --admin-token <token>` so it does not
change between runs, and keep it out of source control
(`--dart-define=DEV_MOCKS_TOKEN=...`). The read fails after `timeout` (5
seconds by default) and shows as a load error in the Mocks tool; the
app's requests never wait longer than `readyTimeout`. Pass `dio:` for a
proxy or certificate setup; it may be the app's own Dio with the kit's
interceptors (the read of the mocks is never mocked itself).

It is plain HTTP: anyone on that network can read and change the mocks
on their way to the phone. Use it on a trusted network only, and allow
cleartext in debug builds only: on Android 9+, a debug-only
`network_security_config` that allows cleartext to your computer's
address; on iOS, an App Transport Security exception in the debug
configuration only.

## Choosing a way

| | In the app | `mock serve` | WireMock (`mock start`) |
| --- | --- | --- | --- |
| Needs | the kit, Dio | Dart | Docker |
| Clients | the app's Dio only | any HTTP client | any HTTP client |
| Switch on | Mocks tool | point the base URL at it | point the base URL at it |
| Calls without a mock | real API (or 404) | 404 (or proxy) | 404 (or proxy) |
| State, `{{seq}}`, scenario delay | yes | yes | partly (see the format reference) |
| Encryption hooks | yes (`transform`) | no | no |
| Edits | export again, or `url` source | hot reload | `mock start` again |
| Best for | testers on a debug build | local work, web, other teams | a shared, standard mock server |

To point the app at `serve` or WireMock, switch its base URL to
`http://<computer-ip>:8080` (an environment switch in a quick action,
then `DebugAppRestart.instance.restart()`; see
[Environment and restart](setup.md#environment-and-restart)).

## Importing

```sh
dart run devscope:mock import bruno path/to/collection
dart run devscope:mock import postman shop.postman_collection.json
dart run devscope:mock import openapi openapi.yaml
dart run devscope:mock import har calls.har
dart run devscope:mock import wiremock path/to/wiremock
dart run devscope:mock record --target https://staging.example.com
```

| Source | Reads |
| --- | --- |
| `bruno <folder>` | A Bruno collection of `.bru` files (the YAML OpenCollection format is not read). Each request with saved examples is an endpoint, each example a response named by its title. By default only folders named like `00 API reference`; `--folder <name>` picks one, `--all` reads every request. `--env <name>` reads `environments/<name>.bru` variables (see Privacy below). |
| `postman <file>` | A collection v2.1 (or v2.0) export: requests with saved responses. `--folder`, and `--env <file>` for an environment export. |
| `openapi <file>` | OpenAPI 3.0 or 3.1, YAML or JSON: operations, with `examples`/`example`, or a minimal value built from the schema. Swagger 2 must be converted first. |
| `har <file>` | A HAR 1.2 file: a browser's, or the Network inspector's HAR export (already masked). `--host` keeps one host. |
| `wiremock <folder or file>` | WireMock stub mappings: a folder with `mappings/` and `__files/`, one mapping file, or the JSON of `GET /__admin/mappings`. See [From WireMock](#from-wiremock). |
| `record --target <url>` | A proxy on `127.0.0.1:8081` (`--port`, `--host`) in front of the real API: point a client at it, use the flows, press Ctrl-C. `--max-body <MB>` (default 10; 413 over it), `--upstream-timeout <seconds>` (default 30; 504 past it). An `http://` target on another computer is refused unless `--allow-insecure-proxy`. |

- Ids in recorded paths (numbers, UUIDs) become `{id}` parameters unless
  `--keep-ids`; `{{baseUrl}}` and `:id` in collections become paths and
  parameters.
- Imports merge: an existing response is never overwritten without
  `--force`, and duplicate answers are left out. Your comments and layout
  stay; only a file in flow style (`responses: [{…}]`) is written whole,
  with the comments at its top.
- Imported responses have no `when` (except from WireMock): the first
  answers until you add conditions or force one (a `TODO` comment in the
  file says so).
- A path the format cannot hold is rewritten: a parameter named twice is
  numbered (`{id}`, `{id2}`), a space becomes `%20`, and a parameter that is
  only a part of a segment (`{name}.json`, `{id}:activate`) becomes a
  `pathPattern`.
- Every `{{` in imported data is escaped (`\{{`), valid templates
  included: imported content never becomes a live template. Remove the
  `\` where you want one.
- **Privacy.** Every import runs the privacy check and replaces
  real-looking phones (international and Iraqi mobile formats), emails,
  cards, IBANs and tokens with your `fake:` values, in the fields of XML,
  form and other text bodies too; secret headers (`Authorization`,
  `Cookie`, `Set-Cookie`, `X-Auth`, `Authentication`, API keys) are
  dropped. The
  report, also saved in `mocks/.generated/import_<format>.txt`, lists
  where each value was replaced, never the value. Then the folder is
  validated. The check also covers map keys, descriptions, path segments
  (ids kept by `--keep-ids` included: a real-looking one becomes
  `{value}`) and the source named in the header comment.
- **Environment values.** With `--env` (Bruno) or an environment file
  (Postman), every variable value of 6 characters or more is replaced,
  wherever it appears, by `test-<variable-name>` (except values in
  `allow:`), and the report lists each replacement.
- **Record with a test account only.** The check replaces what it
  recognises; a name, an address or a balance can stay. Review the files
  before you commit them. `record` passes calls on with their headers,
  `Authorization` and cookies included, and reports the first of each;
  with `--host` other than this computer it prints a warning. A call is
  kept before its answer is written, and Ctrl-C waits (at most 5 seconds)
  for calls in flight.

### From a call on the phone

Open the call in the Network inspector and tap **Share as mock file**. Put
the file in `mocks/endpoints/` and replace the masked values (`****`,
`(redacted)`) with made-up ones. For many calls at once, export the
inspector's HAR and run `mock import har`. To replay an answer on the phone
until the app restarts, use **Mock this response** instead.

### From WireMock

Stubs with the same method and URL become one endpoint, in the order
WireMock tries them: by `priority`, then the newest first.

| WireMock | Mocks |
| --- | --- |
| `url`, `urlPath`, `urlPathTemplate`, `urlPathPattern`, `urlPattern` | `path` or `pathPattern`; the query of a `url` becomes `when.query` |
| `queryParameters`, `headers`, `pathParameters`, `formParameters`, `bodyPatterns` | `when` |
| `equalTo`, `contains`, `matches`, `absent`, their negatives, `and`, `or` of texts, `not` | the same checks |
| `equalToJson`, and `matchesJsonPath` with a plain path or a `$[?(@.a == 'x')]` filter | one check per field in `when.body` |
| `scenarioName` and its states | a [state](mocks_format.md#state) key; `Started` is `0` |
| `fixedDelayMilliseconds`, `delayDistribution` | `delay` |
| `fault` | `connectionReset` |

What has no equal is listed in the report:

- A pattern without a `when` form (`customMatcher`, XML, dates, cookies,
  multipart) is left out. That response is then less strict than the stub,
  so it is written last in its file.
- Proxies, webhooks, and stubs that answer every path are left out. Use
  `unmatched:` in `dev_mocks.yaml` instead of the last.
- `equalToJson` also accepts a body with more fields than the stub lists,
  and `ignoreArrayOrder` is not kept: lists are compared in order.
- Priorities order the stubs of one URL. Between URLs, an exact path
  answers first, then one with parameters, then a pattern.
- WireMock templates (`{{randomValue …}}`) are written as text. Rewrite
  them with the [mock helpers](mocks_format.md#templates).
- A secret header (`Authorization`, API keys) is only checked to be there;
  its value is never copied.
- Two real values compared with in one file get different fakes: the
  second is `test-value-2`. Send that value to get its answer.
- A folder written by `mock export wiremock` is refused: change the mocks
  it came from.

## Scenarios and forcing an answer

A scenario sets state, forces a response per endpoint, and can slow or
fail every call:

```yaml
# mocks/scenarios/pin_locked.yaml
name: PIN locked
state: {pin_attempts: 2}
force:
  auth.pin_confirm: locked
```

In the **Mocks** tool: the **Serve mocks** switch, the **Scenario**
picker, **Endpoints** (search by path or id; **Answer with** a response,
or **Automatic (when rules)**), **State** with reset, **Issues** from
validation, and **Recent requests** (masked). Its actions read the mocks
again and reset state and forced answers.

From code: `DevMocks.instance.enable()`, `.disable()`,
`.activateScenario('pin_locked')` (`null` stops it),
`.forceResponse('auth.pin_confirm', 'locked')`, `.resetState()`. They
return `void` and apply at once: the next request sees the change. With
`persistSelection` the choice is written to disk in the background (not
awaited). `activateScenario` and `forceResponse` need the mocks read:
before that they do nothing, so call them after
`await DevMocks.instance.ready` (unknown ids throw an `ArgumentError`).

For a running server:

```sh
dart run devscope:mock scenario --list
dart run devscope:mock scenario pin_locked   # mock serve or WireMock
dart run devscope:mock scenario --set off    # a scenario named "off"
dart run devscope:mock scenario off          # or --off: stop it
```

Pass `--admin-token <token>` when `serve` has one (it is sent as
`X-Dev-Admin-Token`), and `--url` for a server other than the one
of dev_mocks.yaml (`server.host` and `server.port`).

`mock serve` has an admin API under `/__dev/` (`GET /__dev/` lists it):
`GET /__dev/mocks` (the files, for the `url` source), `scenarios`,
`POST /__dev/scenario`, `reset`, `state`, `force`, `requests` (method,
path, status, mock; no headers or bodies), `issues` and `reload`.

**How `mock serve` protects itself:**

- It answers only calls whose `Host` names this computer: `localhost`,
  `127.0.0.1`, `::1`, `10.0.2.2` (Android emulator), `10.0.3.2`
  (Genymotion), the address it listens on and, on `0.0.0.0`, this
  computer's network addresses and host name. Others get 403
  `dev_mock_host_refused`; `--allow-host a,b` adds names (a tunnel's).
- `--admin-token <token>`: every `/__dev/` call needs it as
  `X-Dev-Admin-Token` (else 401). When `--host` is not this computer and
  no token is given, one is made up and printed at start.
- The admin API sends no CORS headers, and its preflights get 403: web
  pages cannot call it. `POST`, `PUT` and `PATCH` must be
  `Content-Type: application/json` (else 415).
- Mock routes send CORS headers (`server.cors`) only to pages served from
  one of the allowed hosts (a Flutter web app on `localhost`).
- Bodies over 10 MB are refused with 413 (`--max-body <MB>`, 1 to 1024);
  admin bodies over 1 MB too.
- `unmatched: {proxy: <url>}`: the target is printed at start (and when a
  reload changes it), with a note that `Authorization` and cookies go
  with the calls; the first forwarded credential header of each name is
  reported. `http://` to another computer is refused (502
  `dev_mock_proxy_insecure`) unless `--allow-insecure-proxy`. The real API
  has 30 seconds to connect and answer (`--upstream-timeout <seconds>`;
  504 `dev_mock_proxy_timeout`), and an answer over the body
  cap is 502. Each `Set-Cookie` is passed on as its own header.
- An error while watching or reloading is printed ("Still serving the
  last mocks") and the server goes on.

## CI

```yaml
- run: dart run devscope:mock validate        # exit 1 on any error
```

`validate` checks the format, templates, scenarios and real-looking
personal data, and prints each issue with its file, line and fix;
warnings do not fail. `--json` prints the result for tools. Exit codes
for every command: 0 done, 1 errors or a failed command, 64 bad usage.
Every command has `--help`, and `--dir <path>` for a mocks folder other
than `mocks/`. An option's value cannot start with `--` (`--dir --force`
is a usage error, "--dir needs a value"); write `--dir=--odd` for such a
value.

## Encrypted APIs

The package knows nothing about your crypto. When request and response
bodies are an encrypted envelope, give the in-app mocks a
`DevMockTransform`, kept in your app's repository in debug-only code:

```dart
final class DebugEnvelopeTransform extends DevMockTransform {
  const DebugEnvelopeTransform(this.crypto);

  final DebugEnvelopeCrypto crypto; // your debug keys and cipher

  @override
  Future<DevMockRequest> decodeRequest(DevMockRequest request) async =>
      request.withBody(jsonDecode(await crypto.open(request.bodyText)));

  @override
  Future<DevMockResult> encodeResponse(
    DevMockRequest request,
    DevMockResult result,
  ) async {
    final envelope = {'data': await crypto.seal(result.body ?? '')};
    return result.copyWith(body: jsonEncode(envelope), json: envelope);
  }
}
```

`decodeRequest` runs before matching (when it throws, the call goes to
the network untouched with `unmatched: passthrough`, and is answered 500
`dev_mock_transform_failed` with `error`); `encodeResponse` runs on the
answer, which your own interceptors then decrypt as they do the
server's (when it throws, the same rule applies). Faults skip it.
`DevMockTransform.functions(...)` takes two functions instead.

`mock serve` and WireMock have no hooks. For them, use one of: a mock
key pair in debug builds, the envelope turned off in debug builds against
the mock server, or fakes at the repository layer.

## Mock CLI reference

`dart run devscope:mock <command> [options]`; `--help` after any
command prints its help. Every command takes `--dir <path>` (the mocks
folder, default `mocks`). Exit codes: 0 done, 1 validation, import or
run failure, 64 bad usage. An option's value may follow `=`
(`--dir=--odd` for a value that starts with `--`).

| Command | Options (default) | What it does |
| --- | --- | --- |
| `init` | `--force` | Creates `dev_mocks.yaml`, `endpoints/example.yaml`, `scenarios/happy_path.yaml` and a `.gitignore`; keeps files already there unless `--force`. |
| `validate` | `--json` | Checks every file (format, templates, scenarios, real-looking personal data); exit 1 on errors. |
| `import <format> <source>` | `--force`, `--folder <name>` (bruno, postman), `--all` (bruno), `--env <name or file>` (bruno, postman), `--host <host>` (har), `--keep-ids` (har) | Formats `bruno`, `postman`, `openapi`, `har`, `wiremock`. Merges, never overwrites unless `--force`. |
| `record` | `--target <url>` (required), `--port` (8081), `--host` (127.0.0.1), `--force`, `--keep-ids`, `--max-body <MB>` (10), `--upstream-timeout <seconds>` (30), `--allow-insecure-proxy` | A recording proxy in front of the real API; Ctrl-C writes the calls as mocks. |
| `export <format>` | `--out <path>` (`dart`: `lib/debug/dev_mocks.g.dart`; `wiremock`: `<dir>/.generated/wiremock`), `--force` | Formats `dart` and `wiremock`. `--force` writes into a folder the command did not write. |
| `serve` | `--port` (`server.port`, 8080), `--host` (`server.host`, 127.0.0.1), `--scenario <id>`, `--poll`, `--admin-token <token>`, `--allow-host <a,b>`, `--max-body <MB>` (10), `--upstream-timeout <seconds>` (30), `--allow-insecure-proxy` | A local mock server with hot reload and the admin API under `/__dev/`. |
| `start` | `--out <path>` (`<dir>/.generated/wiremock`), `--no-export` | Exports to WireMock and runs `docker compose up -d`. |
| `stop` | `--out <path>` (`<dir>/.generated/wiremock`) | Stops the WireMock container. |
| `scenario [<id> \| off]` | `--set <id>`, `--off`, `--list`, `--url <url>` (`<server.host>:<server.port>`), `--admin-token <token>`, `--wiremock`, `--out <path>` (WireMock export) | Switches the scenario of a running `serve` or WireMock. |

## Limits

- In the app, only Dio calls are mocked; other clients can call
  `mock serve` or WireMock.
- Matching is by path (after `basePath`), not host. Bodies are matched
  as JSON, form-urlencoded or text; multipart form data by its text fields;
  binary bodies only as text.
- Templates are a small fixed set of helpers, with no logic or loops.
- State lives in memory: a restart starts over.
- `mock serve` speaks plain HTTP, not HTTPS.
- WireMock cannot express everything (number comparisons, `{{seq}}`,
  some state); the export lists each case. See the
  [format reference](https://github.com/alishawnee/devscope/blob/main/doc/mocks_format.md#wiremock-translation).
  `notEquals`/`notMatches` on query parameters and headers export as
  "absent, or does not match" (`or` of `absent` and `doesNotMatch`); that
  stub shape is not yet verified against a running WireMock.
- Bodies are text: write binary data (images, encrypted envelopes) as
  text, such as base64, and decode it in a `DevMockTransform`.
  `ResponseType.bytes` and `stream` get the UTF-8 bytes of the text.
- The Network chaos tool's mock rules (and the inspector's "mock this
  response") are quick, in-memory answers; Mocks are the files.
