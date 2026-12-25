## 0.1.0

First release: an in-app debug panel for Flutter, compiled out of release
builds, opened by a draggable bug button or a shake of the device.

- **Logs, errors and crashes**: Talker's logs, a tagged logger (`DevLogger`),
  and uncaught errors kept across restarts with the steps before them.
- **Network**: a masked inspector for Dio and any other HTTP client, with
  cURL, HAR export, edit and resend, and the slowest endpoints; network chaos
  to delay, fail or lose requests.
- **Mocks**: your API's answers from YAML files, served in the app or by
  `dart run devscope:mock serve`; imports from Bruno, Postman, OpenAPI, HAR
  and WireMock ([guide](doc/mocks.md)).
- **App**: timeline, state inspector, storage, current user, feature flags,
  clock, app version, environment, start fresh, navigation, deep links and
  test notifications ([guide](doc/custom_tools.md)).
- **UI and accessibility**: tap targets, cut-off text, screen reader view,
  text scale, screen sizes, color vision, layout grid.
- **Performance**: frame times, slow frames, heavy images, closed pages still
  in memory, and running the app as a weak device would
  ([guide](doc/performance.md)).
- **Bug report**: a marked-up screenshot, a recording of the steps, logs and
  calls, masked and shared through the share sheet.
- **QA builds**: the panel in a release build, behind a PIN
  ([guide](doc/release_and_qa_builds.md)).
- **Setup CLI**: `dart run devscope:setup` writes the setup code for the
  libraries your app uses.
