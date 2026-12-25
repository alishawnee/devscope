import 'package:devscope/src/network/chaos/debug_network_fault.dart';

/// A network to try the app on in one tap: a delay, and requests that fail
/// or not. `DebugNetworkChaos.applyPreset` sets it.
///
/// New values may come in a minor release: give a `switch` over it a
/// default case.
enum DebugNetworkPreset {
  /// The device's own network: no delay, no failure.
  normal,

  /// Every request waits 2 seconds.
  slow,

  /// Every request waits half a second, and about 3 in 10 lose their
  /// connection.
  unstable,

  /// Every request fails as it does without a connection.
  noNetwork;

  /// Its name in the Network chaos tool.
  String get label => switch (this) {
    normal => 'Normal',
    slow => 'Slow',
    unstable => 'Unstable',
    noNetwork => 'No network',
  };

  /// How long every request waits.
  Duration get latency => switch (this) {
    normal || noNetwork => Duration.zero,
    slow => const Duration(seconds: 2),
    unstable => const Duration(milliseconds: 500),
  };

  /// The fault every request gets.
  DebugNetworkFault get fault =>
      this == noNetwork ? DebugNetworkFault.offline : DebugNetworkFault.none;

  /// The share of the requests that lose their connection, from 0 to 1.
  double get dropRate => this == unstable ? 0.3 : 0;
}
