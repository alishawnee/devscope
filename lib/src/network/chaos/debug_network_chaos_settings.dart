import 'package:devscope/src/network/chaos/debug_endpoint_rule.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/chaos/debug_network_preset.dart';

/// What the debug network chaos injects: a delay before every request, a
/// fault for every request or a lost connection for some, and rules for
/// single endpoints (a rule wins over both).
class DebugNetworkChaosSettings {
  const DebugNetworkChaosSettings({
    this.latency = Duration.zero,
    this.globalFault = DebugNetworkFault.none,
    this.dropRate = 0,
    this.rules = const [],
    this.isSessionExpiryArmed = false,
  });

  static const DebugNetworkChaosSettings off = DebugNetworkChaosSettings();

  /// The delays offered in the chaos screen.
  static const List<Duration> latencyChoices = [
    Duration.zero,
    Duration(milliseconds: 500),
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
  ];

  /// The shares of lost requests offered in the chaos screen.
  static const List<double> dropRateChoices = [0, 0.1, 0.3, 0.5];

  final Duration latency;
  final DebugNetworkFault globalFault;

  /// The share of the requests that lose their connection, from 0 to 1:
  /// picked at random among those no rule and no [globalFault] answers.
  final double dropRate;
  final List<DebugEndpointRule> rules;

  /// When true, the next request that carries the sign-in token gets a 401,
  /// once, as if the session had expired on the backend.
  final bool isSessionExpiryArmed;

  bool get isActive =>
      latency > Duration.zero ||
      globalFault != DebugNetworkFault.none ||
      dropRate > 0 ||
      rules.isNotEmpty ||
      isSessionExpiryArmed;

  /// The preset the delay, the [globalFault] and the [dropRate] make, or
  /// null when they make none. The [rules] do not count.
  DebugNetworkPreset? get preset {
    for (final preset in DebugNetworkPreset.values) {
      if (latency == preset.latency &&
          dropRate == preset.dropRate &&
          globalFault == preset.fault) {
        return preset;
      }
    }
    return null;
  }

  /// The first rule that matches a request to [uri], or null when the
  /// [globalFault] applies.
  DebugEndpointRule? ruleFor(Uri uri) =>
      rules.where((rule) => rule.matches(uri)).firstOrNull;

  DebugNetworkChaosSettings copyWith({
    Duration? latency,
    DebugNetworkFault? globalFault,
    double? dropRate,
    List<DebugEndpointRule>? rules,
    bool? isSessionExpiryArmed,
  }) {
    return DebugNetworkChaosSettings(
      latency: latency ?? this.latency,
      globalFault: globalFault ?? this.globalFault,
      dropRate: dropRate ?? this.dropRate,
      rules: rules ?? this.rules,
      isSessionExpiryArmed: isSessionExpiryArmed ?? this.isSessionExpiryArmed,
    );
  }
}
