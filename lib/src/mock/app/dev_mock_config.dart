import 'package:devscope/src/mock/app/dev_mock_source.dart';
import 'package:devscope/src/mock/app/dev_mock_transform.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:flutter/foundation.dart';

/// How the app's mocks are served in the app: `DevScopeConfig.mocks`,
/// or `DevMocks.instance.configure` without the panel.
///
/// ```dart
/// if (DebugKit.isEnabled) {
///   DevScope.configure(
///     DevScopeConfig(
///       mocks: DevMockConfig(
///         source: const DevMockSource.generated(devGeneratedMocks),
///       ),
///     ),
///   );
/// }
/// ```
@immutable
class DevMockConfig {
  const DevMockConfig({
    required this.source,
    this.enabledByDefault = false,
    this.unmatched,
    this.initialScenario,
    this.persistSelection = false,
    this.transform,
    this.checksPrivacy = true,
    this.readyTimeout = const Duration(seconds: 5),
  });

  /// Where the mocks folder is read from.
  final DevMockSource source;

  /// Whether mocks answer from the start; off by default, so the app talks
  /// to its real API until a tester turns the Mocks tool on.
  final bool enabledByDefault;

  /// What happens to a request no mock answers, instead of dev_mocks.yaml's
  /// `unmatched:`: `DevMockUnmatched.passthrough()` sends it to the real
  /// API, `DevMockUnmatched.error()` answers 404. In the app, `proxy`
  /// passes through too. Give `error` here, not only in the file, for no
  /// request to leave the device even when the mocks cannot be read: it is
  /// answered 500 then.
  final DevMockUnmatched? unmatched;

  /// The scenario (id or name) active once the mocks are read; none when
  /// null.
  final String? initialScenario;

  /// Whether the Mocks tool's choices (on or off, the scenario, forced
  /// responses) are kept on the device across restarts. Off by default:
  /// a restart starts from [enabledByDefault] and [initialScenario].
  final bool persistSelection;

  /// The app's own encoding of requests and answers (an encrypted
  /// envelope); none when null.
  final DevMockTransform? transform;

  /// Whether real-looking personal data in the mocks is reported in the
  /// Mocks tool's issues (per dev_mocks.yaml's `redaction:`).
  final bool checksPrivacy;

  /// How long a request made while the mocks are read (at start-up) waits
  /// for them, when they may be on (switched on, or a kept choice to
  /// read); past it the request goes on as the switch is then, usually to
  /// the real API (never with [unmatched] `error`). Keeps a slow or unreachable
  /// [DevMockSource.url] from holding the app's requests.
  final Duration readyTimeout;
}
