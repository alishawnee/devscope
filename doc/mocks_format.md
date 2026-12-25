# Mocks format reference

The full reference of devscope's mock files. For what mocks are, how to
serve them and how to wire them into an app, see the
[mocks guide](mocks.md).

One mocks folder (by default `mocks/` at the app's root) is read the same
way by every server: the in-app Dio interceptor, `dart run
devscope:mock serve`, and the WireMock export. Every file is YAML or
JSON (JSON is valid YAML), and every check below is what
`dart run devscope:mock validate` runs.

- [File layout](#file-layout)
- [dev_mocks.yaml](#dev_mocksyaml)
- [Endpoint files](#endpoint-files)
- [Responses](#responses)
- [Matching: `when`](#matching-when)
- [Templates](#templates)
- [State](#state)
- [Response order](#response-order)
- [Faults and delays](#faults-and-delays)
- [Bodies are text](#bodies-are-text)
- [Scenarios](#scenarios)
- [How a request is answered](#how-a-request-is-answered)
- [Privacy check](#privacy-check)
- [Validation messages](#validation-messages)
- [WireMock translation](#wiremock-translation)

## File layout

```
mocks/
├── dev_mocks.yaml          settings (required; .yml or .json also read)
├── endpoints/             one endpoint per file, any sub-folders
│   ├── auth/otp_request.yaml
│   └── orders/status.yaml
├── bodies/                large bodies, referenced by bodyFile
│   └── product.json
├── scenarios/             named presets a tester picks
│   └── pin_locked.yaml
└── .generated/            export and import output (git-ignored)
```

- The folder holding the shallowest `dev_mocks.yaml` is the root; every
  path in the files (`bodyFile`) is relative to it.
- `endpoints/**/*.{yaml,yml,json}` are endpoints and
  `scenarios/**/*.{yaml,yml,json}` scenarios. Only `bodies/**` holds the
  files `bodyFile` reads. Markdown files (a README) are ignored; any
  other file is left out with a note ("is not part of the mocks and is
  left out: body files go under bodies/."). Files that are not mocks are
  never served on `/__dev/mocks` nor exported.
- The map `mock export dart` writes starts with
  `'__dev_mocks_sentinel__': 'devscope mock data'` (`DevMockSet.sentinelKey`
  and `DevMockSet.sentinelValue`). The loader skips it; the release check
  `tool/check_release_excludes_debug_kit.sh` looks for its value, so a
  release build that holds the generated mocks fails the check.
- A data file at the root other than `dev_mocks.yaml` is not read (a note
  says so).
- Files and folders whose name starts with `.` are skipped.
- Files are read in sorted path order, so the result never depends on the
  file system.
- A file with an error is left out; the rest of the folder still works.
  Unknown keys are warnings, not errors, so a newer file still loads.

## dev_mocks.yaml

```yaml
version: 1                       # required
name: Shop API                   # shown in the Mocks tool and mock serve
defaults:
  delay: {min: 50ms, max: 150ms} # or 300ms; none when left out
  status: 200
  headers:
    Content-Type: application/json
server:                          # mock serve and the WireMock export
  port: 8080
  host: 127.0.0.1
  cors: true
unmatched: passthrough           # passthrough | error | {proxy: <url>}
redaction: strict                # strict | warn | off
fake:                            # {{fake.<key>}} values; imports use them
  phone: "964-7700000001"
  name: Test Shop
  email: buyer@example.com
allow: []                        # published test values the check accepts
basePath: ""                     # e.g. /api
```

| Key | Default | Meaning |
| --- | --- | --- |
| `version` | required | Must be `1`. Another number is an error that names the version this devscope reads. |
| `name` | none | A display name. |
| `defaults.status` | `200` | The status of a response without `status` (100 to 599). |
| `defaults.delay` | none | The delay of a response without `delay`. See [durations](#faults-and-delays). |
| `defaults.headers` | none | Headers added to every answer; a response's own header of the same name (any case) wins. |
| `server.port` | `8080` | The port of `mock serve` and of the WireMock container (0 to 65535). |
| `server.host` | `127.0.0.1` | The address `mock serve` listens on and the WireMock port is published on. `0.0.0.0` lets phones on the network call it; `mock serve` then makes up an admin token for `/__dev/` (unless `--admin-token`), and WireMock's `/__admin` is reachable from the network (the compose file, its README and `mock start` warn). |
| `server.cors` | `true` | CORS headers on `mock serve`'s mock routes, for pages served from this computer's names only (never on `/__dev/`); `--enable-stub-cors` for WireMock. |
| `unmatched` | `passthrough` | What happens to a request no mock answers; see below. |
| `redaction` | `strict` | The [privacy check](#privacy-check): `strict` reports real-looking data as errors, `warn` as warnings, `off` not at all. |
| `fake` | none | Named fake values, for `{{fake.<key>}}`. Keys are names (letters, digits, `_`). Quote a phone or a code (`"0770…"`). Never reported by the privacy check. |
| `allow` | none | Exact values the privacy check accepts (a provider's published test card, for example). |
| `basePath` | `""` | A prefix the app puts before every path (`/api`). It must start with `/` and not end with one. Requests whose path starts with it are matched without it. |

**`unmatched`:**

| Value | In the app | `mock serve` | WireMock |
| --- | --- | --- | --- |
| `passthrough` | goes to the real API | 404 JSON | 404 JSON |
| `error` | 404 JSON | 404 JSON | 404 JSON |
| `{proxy: https://api.example.com}` | goes to the real API | forwarded to the URL | forwarded (`proxyBaseUrl`) |

With `error`, a mock that cannot be served fails in the app with a 500
(`dev_mock_failed`), so no request leaves the device. For the same while the
mocks are not read, set it in `DevMockConfig.unmatched` too.

The 404 answer is
`{"error": "dev_mock_unmatched", "message": "No mock matches GET /x…"}`.
`DevMockConfig.unmatched` overrides this setting in the app.

## Endpoint files

```yaml
id: auth.otp_request             # optional
description: Sends a one-time code.
request:
  method: POST                   # or [GET, HEAD], or ANY
  path: /v1/auth/otp/request     # or pathPattern: '<regex>'
response_order: first-match      # or sequence
state: otp_attempts              # optional state key
initialState: 0                  # optional, with state
responses:
  - name: ok
    body: {sent: true}
```

| Key | Meaning |
| --- | --- |
| `id` | Letters, digits, `.`, `_` and `-`. By default the file's path under `endpoints/` without extension, folders joined by `.`: `endpoints/auth/otp_request.yaml` is `auth.otp_request`. Must be unique. |
| `description` | Shown in the Mocks tool. |
| `request.method` | One method, a list, or `ANY` (every method). Case does not matter. A method outside GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS is a warning. |
| `request.path` | The path, starting with `/`, without query or fragment. A whole segment in braces is a parameter: `/v1/orders/{id}`. Empty segments are ignored, so `/v1/orders/` matches `/v1/orders`. Percent-encoded or not is the same: write a space as `%20`. |
| `request.pathPattern` | A regular expression for the whole path (anchored for you). Named groups are path parameters: `'/static/(?<file>[a-z0-9_\-]+)\.txt'`. Quote it with single quotes so backslashes stay as written. Exactly one of `path` and `pathPattern`. |
| `response_order` | `first-match` (default) or `sequence`; `responseOrder` is accepted too. See [Response order](#response-order). |
| `state` | A state key this endpoint uses: a bare `setState: increment` changes it. See [State](#state). |
| `initialState` | The key's starting value (number, text or bool). Without `state` it is a warning. |
| `responses` | A non-empty list of [responses](#responses). |

An endpoint is found by its `id` or by `"METHOD /path"` as written in
`request` (`"POST /v1/orders"`), in scenarios, the Mocks tool and
`DevMocks.forceResponse`.

Two files with the same method and path are a warning: the one read first
answers, and the second only when none of the first one's responses
match.

## Responses

```yaml
responses:
  - name: wrong_code             # unique in the file
    description: The code is wrong.
    status: 401                  # default: defaults.status
    when: {body: {otp: {notEquals: "000000"}}}
    headers:
      X-Request-Id: "{{uuid}}"
    body:                        # a JSON value, or text
      error: wrong_otp
      attempts: "{{json state.otp_attempts}}"
    template: true               # default true; false sends {{ }} as text
    delay: 1s
    setState: increment
  - name: ok
    bodyFile: bodies/otp_ok.json # instead of body
  - name: slow_timeout
    fault: timeout
```

| Key | Meaning |
| --- | --- |
| `name` | Unique in the file; scenarios, the Mocks tool and the network inspector's badge use it. Default `response_<n>`. |
| `description` | Shown in the Mocks tool. |
| `status` | 100 to 599; `defaults.status` when left out. |
| `when` | The conditions; all must hold. Left out, the response always matches. See [Matching](#matching-when). |
| `headers` | Response headers; values may be templates. A header given twice (any case) is an error. |
| `body` | A JSON value (map, list, number, bool) or text. A JSON body gets `Content-Type: application/json` unless a header sets it. |
| `bodyFile` | A file under `bodies/`, relative to the mocks root (`bodies/order.json`). A `\` is read as `/`; a leading `/` or `~`, a `:` or a `..` segment is an error. A `.json` file that parses is a JSON body (templates in its strings); any other file is text (templates in the whole text). |
| `template` | `false` sends the body and headers as written, `{{` included. |
| `delay` | This response's delay; see [durations](#faults-and-delays). |
| `setState` | Changes to state when this response answers; see [State](#state). |
| `fault` | `timeout`, `connectionReset`, `offline` or `emptyResponse`; see [Faults](#faults-and-delays). |

`body` and `bodyFile` together are an error. With no body, the answer has
an empty body.

## Matching: `when`

```yaml
when:
  query: {lang: ar, page: {present: true}}
  headers: {Authorization: {present: false}}
  pathParams: {id: {oneOf: ["0", "999"]}}
  body:
    phone: {notMatches: '^964-7[0-9]{9}$'}
    "items[0].sku": SKU-0
    user: {id: 1}                # nested: the same as "user.id": 1
  bodyText: {contains: "<status>"}
  state: {otp_attempts: {lessThan: 3}}
```

| Section | Reads |
| --- | --- |
| `query` | Query parameters; a repeated one is a list (check it with `contains`). |
| `headers` | Request headers; names ignore case. |
| `pathParams` | The `{name}` parameters of `path`, or the named groups of `pathPattern`. Naming a parameter the path does not have is an error. |
| `body` | The decoded body: JSON (when the content type says JSON, or the text starts with `{` or `[`), form-urlencoded, or the text fields of multipart form data (a repeated field is a list). Keys are body paths: `a.b`, `items[0].sku`. A map whose keys are not checks is a nested object. |
| `bodyText` | The body as text (for XML, plain text, or anything not decoded). |
| `state` | Mock [state](#state) values. |

**Checks.** A plain value means `equals`. Otherwise a map of one or more
checks, all of which must hold:

| Check | Holds when |
| --- | --- |
| `equals: v` | the value is there and equals `v`. Numbers and text compare loosely: `"1"` equals `1`. |
| `notEquals: v` | the value is missing, or differs from `v`. |
| `contains: v` | text containing `v`, a list with an item equal to `v`, or a map with the key `v`. |
| `matches: '<regex>'` | the value (as text) contains a match; anchor with `^…$` for a whole match. |
| `notMatches: '<regex>'` | the value is missing, or has no match. |
| `present: true` | the value is there (`false`: it is missing). |
| `absent: true` | the value is missing (`false`: it is there). |
| `oneOf: [a, b]` | the value equals one of the list. |
| `lessThan: n` | the value is a number (or numeric text) below `n`. |
| `greaterThan: n` | the value is a number (or numeric text) above `n`. |

A list as a condition is an error: write `oneOf: [...]` to accept several
values, or `equals: [...]` to compare a whole list.

## Templates

Strings in `body`, `bodyFile` contents and header values can hold `{{…}}`
tags: a small, safe Handlebars-like subset, with no code execution. An
unknown helper or argument is a validation error.

| Tag | Gives |
| --- | --- |
| `{{now}}` | The time, ISO-8601 UTC. |
| `{{now plus=5m}}`, `{{now minus=1d}}` | The time moved by a [duration](#faults-and-delays). |
| `{{now format=epochMillis}}` | Also `epochSeconds`, and `iso` (the default). |
| `{{uuid}}` | A random version 4 UUID. |
| `{{randomInt min=1 max=9}}` | A random integer, both bounds included (default 0 to 100; `max - min` under 2^32). |
| `{{seq}}` | How many times this endpoint has answered, from 1. |
| `{{request.method}}`, `{{request.path}}` | The method (upper case) and path (without query, and without `basePath`). |
| `{{request.pathParams.id}}` | A path parameter. |
| `{{request.query.page}}` | A query parameter. |
| `{{request.headers.x-request-id}}` | A header, any case. |
| `{{request.body}}`, `{{request.body.items[0].sku}}` | The decoded body, or a path into it. |
| `{{state.otp_attempts}}` | A state value, after this response's `setState`. |
| `{{fake.phone}}` | A `fake:` value of dev_mocks.yaml; an undefined key is an error. |

- **Types.** A tag renders as text. To keep a JSON type, start the tag
  with `json` and make it the whole string value:
  `id: "{{json seq}}"` is the number `1`, `items: "{{json
  request.body.items}}"` the list. Inside longer text, `json` writes the
  value JSON-encoded.
- **Escape.** `\{{` is a literal `{{`. Imports write every `{{` of the
  imported data as `\{{`, so imported content never becomes a live
  template.
- **Arguments** are `name=value`, optionally quoted: `{{now plus='5m'}}`.
- A missing value (an absent header) renders as empty text, or `null`
  with `json`.

## State

State is a set of named values (numbers, text or bools), kept in memory by
the server that answers (the app, `mock serve`), so flows such as a
lockout after wrong codes work:

```yaml
state: pin_attempts
responses:
  - name: locked
    status: 423
    when: {state: {pin_attempts: {greaterThan: 1}}}
    body: {error: pin_locked}
  - name: ok
    when: {body: {pin: "1234"}}
    body: {confirmed: true}
    setState: reset
  - name: wrong_pin
    status: 401
    setState: increment
```

- Every key named in a `setState` or `when.state` starts at `0`; an
  endpoint's `state:` with `initialState:` sets another start value. A
  scenario's `state:` sets values when it is activated.
- `setState: {<key>: <change>}` changes any key; a bare
  `setState: <change>` changes the endpoint's `state:` key (an error
  without one).

| Change | Does |
| --- | --- |
| `increment`, `decrement` | Adds or takes 1. |
| `reset` | Back to the start value. |
| `{add: n}` | Adds `n` (may be negative). |
| `{set: v}`, or a plain value | Sets the value. |

- State changes before the body is rendered, so `{{state.x}}` shows the
  new value.
- Resetting state (the Mocks tool, `POST /__dev/reset`, activating a
  scenario) sets every key back to its start value plus the active
  scenario's values, and restarts every `{{seq}}` and `sequence` count.
- State lives in memory: an app restart or a new `mock serve` starts
  over. `DevMockConfig.persistSelection` keeps the switch, scenario and
  forced responses, not state.

## Response order

- **`first-match`** (default): the first response whose `when` holds
  answers. If none holds, the next endpoint matching the path is tried,
  then the `unmatched` policy.
- **`sequence`**: responses answer in order, one per call, and the last
  repeats: polling, retries. `when` is not used (an error when present).

```yaml
response_order: sequence
responses:
  - name: pending
    body: {status: pending}
  - name: pending_again
    body: {status: pending}
  - name: shipped
    body: {status: shipped}
```

A forced response (from a scenario, the Mocks tool or the admin API) wins
over both orders.

## Faults and delays

**Durations** are `300ms`, `1.5s`, `2m`, `1h`, `1d`, or a bare number of
milliseconds. A delay can be a range, `{min: 100ms, max: 800ms}`, picked
at random per call.

The delay of a call is the active scenario's `delay`, else the response's,
else `defaults.delay`. A fault is the scenario's `fault`, else the
response's.

| Fault | In the app (Dio) | `mock serve` | WireMock |
| --- | --- | --- | --- |
| `timeout` | a connection timeout `DioException` | holds the call 60 s, then drops it | waits 120 s |
| `connectionReset` | a connection error | closes the connection | `CONNECTION_RESET_BY_PEER` |
| `offline` | a connection error | closes the connection | `CONNECTION_RESET_BY_PEER` |
| `emptyResponse` | the status and headers, no body | the same | the same |

A fault other than `emptyResponse` sends no answer, so `status`, `headers`
and a body next to it are ignored (a warning).

In the app, Network chaos runs before the mocks: its fault wins, and its
delay adds to the mock's. A mock delay honours the request's
`cancelToken` (it fails at once, `DioExceptionType.cancel`) and its
`receiveTimeout` (a longer delay fails as
`DioExceptionType.receiveTimeout` once it passes).

## Bodies are text

A body, inline or in a `bodyFile`, is text (JSON is text too). Write
binary data, such as an image or an encrypted envelope, as text (base64,
for example) and decode it in the app's `DevMockTransform`. A request
with `ResponseType.bytes` or `ResponseType.stream` gets the UTF-8 bytes
of the text.

## Scenarios

A scenario is a named preset a tester picks: start state, forced
responses, and an optional delay or fault for every call. Its id is its
file name (`scenarios/pin_locked.yaml` is `pin_locked`).

```yaml
name: PIN locked
description: The user already typed two wrong PINs.
state: {pin_attempts: 2}
force:
  auth.pin_confirm: locked        # endpoint id: response name
  "POST /v1/orders": timeout      # or "METHOD /path"
delay: 2s                         # every call, optional
fault: null                       # every call, optional
```

| Key | Meaning |
| --- | --- |
| `name`, `description` | Shown in the Mocks tool and `mock scenario --list`. |
| `state` | State values set when the scenario starts. |
| `force` | A response name per endpoint (by id or `"METHOD /path"`). An unknown endpoint or response is an error that suggests the closest name. |
| `delay` | Replaces every response's delay. |
| `fault` | Every call fails this way. |

Activating a scenario (or turning it off) resets state. Forced responses
picked by hand (the Mocks tool, `POST /__dev/force`) win over the
scenario's.

## How a request is answered

1. `basePath` is removed from the path, when the path starts with it.
2. Endpoints whose path matches, best first: exact paths, then paths with
   `{parameters}` (a literal segment before a parameter, left to right),
   then `pathPattern`s in file order. The host is not compared.
3. The first of them that allows the method and yields a response
   answers: its forced response, else by its `response_order`.
4. None: the `unmatched` policy.
5. The response's `setState` runs, the delay is picked, then the body and
   headers are rendered.

Given the same files, clock and random seed, the answer is always the
same (the engine takes a clock and a `Random` for tests).

## Privacy check

Mocks are committed to the app's repository, so they must hold fake data
only. The check uses the kit's masking rules on endpoint ids, request paths,
response names and bodies, every file under `bodies/`, headers, the names and
values `when` compares, state, descriptions and YAML comments, and reports:

- phone numbers (international `+…`; the CLI also reads Iraqi mobile
  formats such as `07XXXXXXXXX` and `9647XXXXXXXXX`, and the app adds the
  formats of `DevScopeConfig.redaction`),
- emails outside reserved test domains (`example.com`, `.test`,
  `.invalid`…),
- Luhn-valid card numbers and IBANs with valid check digits,
- bearer tokens and JWTs,
- personal fields (`phone`, `iban`, `nationalId`…) holding a long number
  (a date, such as a `birthDate`, is not one), and secret fields (`token`, `apiKey`…) holding a long random-looking
  value, in the fields of a text too: XML (`<token>…</token>`), a form
  (`access_token=…`), JSON kept as a string,
- `X-Auth` and `Authentication` headers holding such a value.

Never reported: `fake:` and `allow:` values (as a whole: a `1234` there does
not hide a longer number holding it), `{{…}}` tags, short
placeholder bearer tokens, and values containing `fake`, `test`,
`example`, `dummy`, `mock`, `sample`, `xxxx`, `0000000` or `1234567`.

A finding is an error with `redaction: strict`, a warning with `warn`,
and nothing with `off`. Findings never remove a file: they fail
`mock validate`. The message shows the value masked, never whole.

## Validation messages

Every issue reads like a compiler message, with what is wrong and how to
fix it:

```
error: endpoints/auth/otp.yaml:12: responses[1].status: must be a whole number from 100 to 599, got the text "ok". Write an HTTP status, e.g. 200.
warning: endpoints/orders/create.yaml:9: responses[0].staus: unknown key "staus", ignored. Did you mean "status"?
```

`mock validate --json` prints
`{ok, dir, endpoints, scenarios, errors, warnings, issues: [{severity, file, line, keyPath, message}]}`.
Errors exit 1; warnings and notes do not.

Common ones:

| Message (shortened) | Fix |
| --- | --- |
| `dev_mocks.yaml: is missing` | Create it with `version: 1` (`mock init` writes one). |
| `version N is not supported` | Write version 1, or upgrade devscope. |
| `there are several settings files` | Keep one of dev_mocks.yaml, .yml, .json. |
| `is not valid YAML or JSON` | Check the indentation and quotes on that line. |
| `unknown key "x", ignored. Did you mean …` | A warning: fix the spelling. |
| `request: needs a path` / `has both path and pathPattern` | Keep exactly one. |
| `"{id}x": a parameter must be a whole segment` | Use `pathPattern` for partial matches. |
| `holds a query or fragment` | Match the query with `when.query`. |
| `is not a valid regular expression` | Quote the pattern with single quotes. |
| `the name "x" is already used in this file` | Response names are unique per file. |
| `the id "x" is already used by …` | Set a different `id:`. |
| `has both body and bodyFile` | Keep one. |
| `"x" does not exist` (bodyFile) | Paths are relative to dev_mocks.yaml. |
| `"x" is not under bodies/` (bodyFile) | Move the body file under bodies/. |
| `"x" must be relative to the mocks folder, without ".."…` (bodyFile) | Write a path such as `bodies/order.json`. |
| `is not part of the mocks and is left out` (a note) | Move body files under bodies/; other files are not read. |
| `max - min must be under 4294967296` | Narrow the `randomInt` range. |
| `response_order: sequence … so when is not used` | Remove `when`, or use first-match. |
| `a bare value changes the endpoint's state key, but the endpoint has none` | Add `state: <key>`, or write `setState: {<key>: …}`. |
| `the path has no parameter "x"` | `when.pathParams` must name a `{x}` of the path. |
| `unknown check "x". Did you mean …` | One of the [checks](#matching-when). |
| `a list is not a condition` | Use `oneOf: [...]` or `equals: [...]`. |
| `bad template: unknown helper "x"` | One of the [helpers](#templates). |
| `{{fake.x}} is not defined` | Add `x:` under `fake:`. |
| `no endpoint has the id or route "x"` (scenario) | Use an endpoint id or `"METHOD /path"`. |
| `… has no response named "x"` (scenario) | Use one of the listed names. |
| `looks like a real phone number (+96…). Mocks must hold fake data only` | Replace it with a made-up value or `{{fake.<key>}}`, or add a published test value to `allow:`. |

## WireMock translation

`dart run devscope:mock export wiremock` writes, under
`mocks/.generated/wiremock/` (or `--out`): `mappings/*.json` (one stub per
response, plus `_dev_unmatched.json`), `__files/` (body files),
`docker-compose.yml` (image `wiremock/wiremock:3.13.2`, started with
`--local-response-templating --disable-gzip`, and `--enable-stub-cors`
when `server.cors`), `dev_export.json` (scenario states, for
`mock scenario --wiremock`) and a `README.md` listing what could not be
exported. Mocks with errors are not exported.

The compose file names its project `dev-mocks-<slug>` (from `name` in
dev_mocks.yaml, else the mocks folder's name), so two apps' containers do
not replace each other. Ports are published on `server.host`
(`127.0.0.1` by default, and for a name such as `localhost`: Docker takes
IP addresses only); with `0.0.0.0` the compose file, its README and
`mock start` warn that `/__admin` is reachable from the network.

The `or` of `absent` and `doesNotMatch` written for `notEquals` and
`notMatches` on query parameters and headers follows WireMock's matcher
documentation, but has not yet been checked against a running WireMock.

| Mocks | WireMock |
| --- | --- |
| `path` without parameters | `urlPath`, escaped as clients send it |
| `path` with `{id}` | `urlPathTemplate` |
| `pathPattern` | `urlPathPattern` |
| `basePath` | prefixed to every URL |
| `method` list / `ANY` | one stub per method / `ANY` |
| `first-match` order | stub `priority`, in file order |
| `when.query`, `when.headers` | `queryParameters`, `headers` |
| `when.pathParams` | `pathParameters` |
| `when.body` | `bodyPatterns` with `matchesJsonPath` |
| `when.bodyText` | a body pattern |
| `equals`, `contains` | `equalTo`, `contains` |
| `notEquals` | `doesNotMatch` (on query parameters and headers: `or` of `absent: true` and `doesNotMatch`, since the mocks accept a missing value) |
| `matches`, `notMatches` | `matches`, `doesNotMatch` (unanchored, as in the mocks; `notMatches` on query parameters and headers as `notEquals`) |
| `present`, `absent` | `matches: '(?s).*'`, `absent` |
| `oneOf` | `matches` with the values as alternatives |
| several checks on one key | `and` |
| `delay` / range | `fixedDelayMilliseconds` / `delayDistribution: uniform` |
| `fault: connectionReset` | `CONNECTION_RESET_BY_PEER` |
| `{{now plus=5m}}` | `{{now offset='5 minutes'}}` |
| `{{now format=epochMillis}}` | `{{now format='epoch'}}` |
| `{{uuid}}` | `{{randomValue type='UUID'}}` |
| `{{randomInt min=1 max=9}}` | `{{randomInt lower=1 upper=10}}` |
| `{{request.pathParams.id}}` | `{{request.path.id}}` |
| `{{request.query.x}}`, `{{request.headers.x}}` | `{{request.query.x}}`, `{{request.headers.x}}` |
| `{{request.body.a.b}}` | `{{jsonPath request.body '$.a.b'}}` |
| `{{fake.x}}` | the value, written in |
| a state key with few values, changed by `increment`, `reset` or values | a WireMock scenario `dev state <key>` |
| `response_order: sequence` | a WireMock scenario `dev sequence <id>` |
| scenario `force` | stubs in the scenario `dev scenario`, whose state is the mock scenario's id |
| `unmatched: {proxy: url}` | a low-priority `proxyBaseUrl` stub |

**Not expressible in WireMock** (each case is listed in the export's
output and README.md; the stub is then less strict than the mock, or the
value fixed):

- `lessThan` and `greaterThan`; on a body path, any `present` or
  `absent` check other than a lone `present: true`;
- `when.pathParams` on a `pathPattern` route, and
  `{{request.pathParams.x}}` there (written as the whole path);
- loose equality (`"1"` equals `1`) and case-insensitive header values:
  WireMock compares text exactly;
- `{{seq}}` (written as 1, or as the call number in a `sequence`);
- `{{state.x}}` (written as its start value), and state that uses
  `decrement` or `add`, mixes counts and values, holds more than 50
  values, or an endpoint using several state keys (its `when.state` and
  `setState` are left out);
- state combined with `response_order: sequence`;
- a scenario's `state` for keys not exported, and its `delay` and
  `fault` (they apply in the app and `mock serve` only);
- `fault: offline` (a connection reset in WireMock) and `fault: timeout`
  (a 120 s delay: set the app's timeout below it);
- `{{json request.body.x}}` on a text value (written without quotes);
- a `now` offset below a second (rounded to seconds);
- `basePath` is required in WireMock, while the in-app engine also
  accepts paths without it.
