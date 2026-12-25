import 'dart:async';

import 'package:devscope/devscope.dart';

import 'dev_mocks.g.dart';

/// Serves example/mocks (a fake shop API) in the app, from the generated
/// const map: the panel's Mocks tool turns them on and picks a scenario.
///
/// `dioInterceptors()` always holds the mock interceptor, so this may run
/// before or after the app's `Dio` is built. An app that configures the
/// kit itself sets `DevScopeConfig.mocks` instead. Does nothing in
/// release builds, which drop the generated map.
void configureExampleMocks() {
  if (!DebugKit.isEnabled) return;
  unawaited(
    DevMocks.instance.configure(
      const DevMockConfig(source: DevMockSource.generated(devGeneratedMocks)),
    ),
  );
}
