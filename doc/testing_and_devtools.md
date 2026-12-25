# Testing and DevTools

- [Testing apps that use the kit](#testing-apps-that-use-the-kit)
- [DevTools hooks](#devtools-hooks)

## Testing apps that use the kit

- Reset the kit between tests: `tearDown(DevScope.reset);`.
- Under `flutter test`, the crash recorder stays off, so the test
  framework keeps its own error handlers.
- Pass `opensOnShake: false` in tests.
- The panel animates. Use `pump(duration)`, or `pumpAndSettle()` once it
  is open.
- To test with the kit compiled out:
  `flutter test --dart-define=DEBUG_KIT=false`.
- `DebugStateLog`, `DebugFeatureFlags`, `DebugNetworkChaos` and
  `DevMocks.instance` are singletons. `DevScope.reset()` clears them (the
  crash file on disk is kept; use `clearPersistedData()` for that).
- To test against mocks, load them with `DevMockSource.map({...})`, or
  use the pure-Dart engine from `package:devscope/dev_mocks.dart`
  (`DevMockSet.load`, `DevMockEngine`) with a fixed clock and `Random`.

## DevTools hooks

In debug builds the kit registers read-only VM service extensions. They
answer masked JSON to DevTools, scripts or coding agents connected to the
app:

| Extension | Returns |
| --- | --- |
| `ext.devscope.logs` | The last log lines (`limit`, default 300). |
| `ext.devscope.network` | The last calls as HAR (`limit`, default 50). |
| `ext.devscope.timeline` | The timeline, oldest first. |
| `ext.devscope.state` | Each piece of state's status and latest masked value. |
| `ext.devscope.crashes` | Recorded crashes, newest first. |

`limit` is kept within 1 to 1000; a value that is not a number uses the
default.

The names are exported as `debugServiceExtensionNames`. Call them with
`callServiceExtension` from `package:vm_service`, passing `limit` as a
string argument. Nothing can be changed through these extensions.
