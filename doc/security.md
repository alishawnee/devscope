# Security and masking

What the kit masks, what it guarantees, and what it does not.

- [Masking personal data](#masking-personal-data)
- [Security](#security)

## Masking personal data

`SensitiveDataRedactor` masks data before the kit stores, shows or exports
it. Names are compared without case, `_`, `-` or spaces, so
`access_token`, `accessToken` and `Access-Token` match.

**By field name**

- Secrets are replaced with `(redacted)`: tokens, passwords, secrets, API
  and private keys, `Authorization` and cookie headers, signatures, PINs,
  OTPs, CVV/CVC, passcodes, `jsessionid`, `phpsessid`, `tpin`, `totp`, `hotp`, `sid`, `nonce` and
  card expiry fields. Names whose last word is `token`, `secret`,
  `apiKey`, `secretKey`, `password`, `pwd`, `passphrase`, `pin`, `otp`, `cvv`, `cvc`, `passcode`,
  `securityCode`, `pinCode`, `otpCode`, `verificationCode`, `pinValue`,
  `otpValue`, `sessionId`, `csrf`, `xsrf`, `passwordConfirmation`,
  `passwordHash`, `accessKey`, `subscriptionKey`, `signature` or
  `securityAnswer`, `jwt`, `encryptionKey`, `signingKey`, `accessCode`,
  `confirmationCode`, `recoveryCodes`, `seedPhrase`, `codeVerifier` (and
  others alike: `passwordNew`, `pinHash`, `apiKeys`) are masked too, as are
  `tokens`, `cookies`, `track2` and `expiryMonth`, so
  `transactionPin`, `smsOtp`, `cardCvv`, `newPinCode`,
  `smsVerificationCode`, `X-Session-Id` and `X-CSRF-Token` are caught,
  while `spin`, `mapping` and a bare `code` (usually an error code; add it
  with `extraSecretKeys` if it is your OTP field) stay readable.
- Personal fields keep their last four characters (`****1234`): card,
  account, IBAN, national ID, passport, document and phone numbers
  (`accountNumber`, `accountNo` or a list such as `phoneNumbers`), and names ending in `email`.
- People's names and birth dates are masked whole: names ending in
  `fullName`, `firstName`, `middleName`, `lastName`, `surname`,
  `familyName`, `givenName`, `motherName`, `holderName`, `dob`,
  `cardHolder`, `nameOnCard`, `dateOfBirth`, `birthDate` or `birthday`. A bare `name` stays readable.

A number after a name does not change it (`password2`). A nested field
written flat is masked by the names in it: any of them in brackets
(`user[password]`, in queries and forms), the last one of a path
(`user.password`, `user/password`) or after a prefix (`ns2:pin`,
`@password`). Long names are found in a name written as one word too
(`userpassword`, `authtoken`, `customerphone`); short ones such as `pin`
need a word of their own, or their own name in `extraSecretKeys`.

**In free text** (log lines, URLs, bodies that are not JSON):

- `key: value` and `key=value` pairs, by the names above, in JSON kept as a
  string inside other JSON (`{\"password\":\"…\"}`) too.
- A `Cookie` or `Authorization` header is masked to its end, with every
  cookie and `Digest` part in it.
- XML elements that hold only text (`<ns:password>…</ns:password>`), by the
  same names.
- Bearer tokens, JWTs and Firebase push tokens.
- The password of a link (`https://user:password@10.0.0.5`), or a token in
  place of its user, on any host, and in a link escaped inside another one.
- Email addresses keep only their domain (`****@example.com`), with the `@`
  escaped in a link (`%40`) too. Asset names
  such as `icon@2x.png` are left alone.
- IBANs with valid check digits.
- Card numbers: 13 to 19 digits starting with 2 to 6 (or 12-digit
  Maestro numbers starting with 50 or 56 to 69), spaces or dashes allowed,
  masked only when the Luhn check holds. Timestamps in milliseconds,
  microseconds or nanoseconds within about 10 years of now stay readable,
  and so do ids of other shapes. Card numbers from schemes outside these
  ranges are masked only under a card field name.
- International phone numbers (`+` and 8 to 15 digits, with spaces, dashes,
  parentheses or dots), plus the local formats you add.
- The same numbers typed with Arabic or Persian digits (`٠٧٧٠…`).

All of these are found in escaped text too: a value encoded inside a link
or a form (`redirect=https%3A%2F%2F…token%3Dabc`, up to three times over),
and JSON or XML kept as text with `\u0022`, `<\/pin>` or `&lt;pin&gt;`. A
text with such escapes is shown the plain way when something in it is
masked.

A field's name is masked like free text too, for data kept by number
(`{"+9647701234567": 5}`).

An HTTP status after a route stays readable (`POST /auth/token: 200 OK`),
and so does a value that is only `required`, `missing`, `invalid`,
`expired`, `empty` or `optional`.

**In URLs**, query parameters are masked like fields of the same name, and
a path segment that looks random (24 or more letters, digits, `_` or `-`:
32 or more hex digits, a JWT, or letters and digits in short words with
few vowels, such as a reset token) keeps only its last four characters.
Endpoint names, slugs (`getUserTransactionHistoryV2`,
`flutter-3-44-release-notes-2026`) and UUIDs stay readable: a UUID is an
id, not a secret. `user:password@` credentials are replaced whole.

Add your own rules:

```dart
DevScopeConfig(
  redaction: DebugKitRedactionRules(
    extraSecretKeys: {'merchantPin'}, // masked whole
    extraPartialKeys: {'walletId'}, // last four kept
    phonePatterns: [
      SensitiveDataRedactor.internationalPhonePattern,
      RegExp(r'\b07\d{9}\b'), // your local format
    ],
  ),
);
```

`SensitiveDataRedactor.iraqiMobilePattern` is included for Iraqi numbers.

A bare `code` field stays readable, because most APIs use it for error
codes. If your OTP field is named `code`, add it to `extraSecretKeys`.

Use the same rules in your own code:

```dart
final safe = SensitiveDataRedactor.standard.redactText(text);
final safeJson = SensitiveDataRedactor.standard.redactValue(decodedJson);
```

## Security

### What the kit guarantees

- **Off in profile and release builds.** See
  [Release-build guarantee](release_and_qa_builds.md#release-build-guarantee-and-ci-check). The
  one exception is a build you make with
  `--dart-define=DEVSCOPE_QA_BUILD=true`; it is
  [gated, expiring and refused against production](release_and_qa_builds.md#qa-builds-testflight-app-distribution),
  and the release check fails on it.
- **Network calls are masked when captured.** URLs, headers and bodies are
  masked before they are stored, so the inspector, HAR, cURL, resend, bug
  report and DevTools extensions never see the raw values the redactor
  recognizes. Form data and binary bodies are stored only as a
  description.
- **Nothing leaves the device by itself.** No network calls, no analytics.
  Data leaves only when a tester uses the share sheet or clipboard, or
  through a connected debugger.
- **Bounded and in memory, except crashes.** The last 500 calls, the
  timeline and state are in memory. The last 20 crashes, masked, are kept
  in the app's private support folder.
- **Crashes expire.** A saved crash is kept 7 days from its last
  occurrence; older ones are dropped when the file is read, at every
  `configure`, even with the Crashes tool hidden or off. The file is
  written atomically, and `DevScope.clearPersistedData()` deletes it.
- **Logs are masked** in the Logs tool and in its copy and share actions.
- **`DevLogger` masks before every output.** Each line's message, error,
  stack trace, fields, tag and caller are masked once, before any sink
  sees it. This includes sinks that run in release, such as a crash
  reporter. No sink receives the raw values, and long texts keep only their
  masked start.
- **Keypad taps are not recorded by label.** A button whose label is a
  keypad key (up to three digits, `*`, `#` or `+`, or a digit with its
  phone letters such as `2 ABC`) or a single character,
  and any button tapped while an obscured text field is focused, is
  recorded by its widget type (`Tap: TextButton`).
- **Resend is guarded.** It refuses requests that still hold masked values
  and asks for confirmation before anything but a GET.
- **Mocks never answer in release builds**, and are off in debug builds
  until a tester turns them on (unless `enabledByDefault`). The Mocks
  tool masks what it shows. `mock validate` and every import check the
  mock files for real-looking personal data; imports replace it with fake
  values and drop secret headers.
- **The mock servers listen on this computer only by default.**
  `mock serve`, `mock record` and the WireMock container bind
  `127.0.0.1` unless you pass `--host` or set `server.host`;
  `mock serve` and `mock record` print a warning when they listen on the
  network. `mock serve` answers only calls addressed to this computer
  (`Host` check), makes up an admin token for `/__dev/` when it listens on
  the network, never sends CORS headers on `/__dev/`, takes only JSON
  admin writes, caps bodies, and refuses an `http://` proxy to another
  computer unless `--allow-insecure-proxy`.

### What the kit does not guarantee

- **A name and its value in two fields** (`{"name": "otp", "value": "1234"}`)
  are not read together: the value stays readable unless its own form shows
  what it is.
- **Masking is based on names and patterns.** It cannot recognize every
  name, address, balance or app-specific field. Add your field names and
  local phone format, and never log personal data on purpose.
- **What `DevLogger` sends in release is your choice.** Its masking is the
  same pattern-based masking. A value it does not recognize, such as a
  name in a message or a field named `note`, reaches your release sinks
  and the services behind them. Log ids and states, not personal data. In
  release, set your field names with
  `SensitiveDataRedactor.configureAppRules` or `redactor:`, because
  `DevScope.configure` does not run there. A sink's own failures and the
  services it calls are outside the kit.
- **Screenshots are not masked automatically.** The in-app capture ignores
  Android `FLAG_SECURE` and iOS secure text entry. Testers must black out
  sensitive areas before sharing, or you can turn capture off with
  `capturesScreenshots: false`.
- **A recording shows everything on the screen**, and cannot be blacked out:
  the app's own keypad with the taps on it, so a PIN too. The phone's
  keyboard is not in it. Record with a test account, and watch it before
  sharing. It is kept in memory only, until another one starts, its report
  is shared and closed, it is removed, `DevScope.clearPersistedData()`
  runs or the app closes. `capturesScreenshots: false` turns it off.
- **Debug builds pointed at production show production data** to anyone
  who holds the device. The panel has no PIN unless you set `qaAccess`.
  Use `--dart-define=DEBUG_KIT=false` for those builds, and do not share
  debug builds outside your team.
- **A QA build's gate and expiry are speed bumps.** Anyone with the binary
  can patch them out, brute-force a short PIN from its hash, or turn the
  device clock back. See the
  [threat model](release_and_qa_builds.md#threat-model). Never ship a QA build to a store.
- **`isProduction` only turns off Edit and resend.** Chaos, mocks and flag
  overrides still work.
- **Edit and resend sends real requests** through your client with the
  current sign-in. A repeated payment without an idempotency key runs
  twice.
- **The crash file is plain JSON** (masked) in the app's support folder.
  It can be included in device backups.
- **Plugin native code ships in release builds.**
- **Mock files bundled as assets ship in release builds.**
  `DevMockSource.assets` reads Flutter assets, which are in every build
  unless your build system bundles them for a debug flavor only. Use
  `DevMockSource.generated` behind `DebugKit.isEnabled`.
- **The mock routes have no authentication.** Anyone who can reach the
  port can call the mocks. `mock serve`'s admin API (`/__dev/`; its
  `GET /__dev/mocks` returns every mock file) needs a token only when one
  is set: always on a network address, not by default on `127.0.0.1`,
  where any program on your computer can call it. WireMock's `/__admin/`
  has no password and reads and changes every stub. Keep only fake data
  in the folder, bind to `127.0.0.1`, and use `0.0.0.0` on trusted
  networks only.
- **The `url` source is plain HTTP.** Someone on the same network can
  read or change the mocks, and see the admin token, on their way to the
  phone. Use it on trusted networks, and allow cleartext traffic in debug
  builds only.
- **`mock record` sees real traffic.** It forwards your requests, sign-in
  included, to the real API, and keeps the answers in memory until it
  writes them. Record with test accounts, and review the files: the
  privacy check cannot recognize every name, address or balance.
- **Mock encryption is yours.** `DevMockTransform` runs your code; keep its
  keys debug-only and out of release builds.
- **It is not a crash reporting or monitoring service.** Native crashes
  end the process before Dart runs. Use a crash reporting service in
  production.

### Reporting a vulnerability

Please do not open a public issue. Open a private security advisory on
GitHub
(https://github.com/alishawnee/devscope/security/advisories/new) with
the details and steps to reproduce.
