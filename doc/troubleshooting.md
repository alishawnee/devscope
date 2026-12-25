# Troubleshooting and FAQ

| Problem | Fix |
| --- | --- |
| No bug button | Pass `DevScope.attach` the same key as your `MaterialApp` or `GoRouter` `navigatorKey`. Check that it is a debug build without `DEBUG_KIT=false`. |
| The button covers something | Drag it. It keeps its place, including across language changes. |
| No screens on the Timeline | Add `DevScope.navigatorObserver()` to the navigator's observers, and check that `timeline` is not in `hiddenModuleIds`. |
| UI and accessibility switches do nothing | Add `DebugUiOverridesScope` in `MaterialApp.builder`. |
| No calls in the Network inspector | Add the interceptors to every `Dio`, including ones created later, or record other clients with `DebugNetworkRecorder`. |
| Empty State tool | Watch your state. With Riverpod, add the observer to the root `ProviderScope`. |
| My crash handler stopped working | Set `FlutterError.onError` and `PlatformDispatcher.onError` before `DevScope.configure`. The kit wraps them. |
| The Android build asks for a higher `compileSdk` | permission_handler needs it. Set the number the error names in `android/app/build.gradle.kts`, for example `compileSdk = 37`. |
| A permission shows as denied on iOS | Enable its macro in the `Podfile`. |
| Personal data appears in a value | Add the field to `redaction`, or give the model its own `toString()`. |
| No Mocks tool | Set `DevScopeConfig.mocks` (or call `DevMocks.instance.configure`), and check that `mocks` is not in `hiddenModuleIds`. |
| Mocks are on but calls reach the API | Use `DevScope.addDioInterceptors(dio)`, or add every interceptor after the first (`skip(1)`), not only the last (older glue with `..add(debugInterceptors.last)` adds mocks and drops chaos), and check the Mocks tool's Issues: a file with an error is left out. |
| The Mocks tool says the `url` source failed | Check that `mock serve` runs with `--host 0.0.0.0`, that the phone reaches the computer, and that `headers:` has the printed `X-Dev-Admin-Token` (a 401 means it is missing or wrong, a 403 `dev_mock_host_refused` that the address is not one of the computer's: pass `--allow-host`). |
| A mocked call never answers in WireMock | `fault: timeout` waits 120 s there; set the app's timeout below it. |

**Can I enable the panel in a profile or release QA build?** Yes, opt-in:
build with `--dart-define=DEVSCOPE_QA_BUILD=true`, a
`DEVSCOPE_QA_EXPIRES` date and `DevScopeConfig.qaAccess`. See
[QA builds](release_and_qa_builds.md#qa-builds-testflight-app-distribution). Without the define,
the panel only runs in debug builds.

**Does it make my release app bigger?** The kit's Dart code is removed.
The native code of its plugins (share_plus, sensors_plus,
permission_handler, connectivity_plus, battery_plus, path_provider,
package_info_plus, device_info_plus) stays.

**I use a custom binding (for example from a monitoring SDK).** Call your
binding's `ensureInitialized()` before `DevScope.configure`, because
`configure` calls `WidgetsFlutterBinding.ensureInitialized()`, and once
Flutter's default binding exists another cannot replace it.
