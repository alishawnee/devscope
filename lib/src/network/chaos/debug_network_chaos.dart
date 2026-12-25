import 'dart:math';

import 'package:devscope/src/network/chaos/debug_endpoint_rule.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos_settings.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/chaos/debug_network_preset.dart';
import 'package:flutter/foundation.dart';
// Prefixed: Flutter's foundation exports `internal` only in recent
// versions, and the floor is 3.44.
import 'package:meta/meta.dart' as meta;

/// The debug network chaos the app runs with: in memory only, so a restart
/// always turns it off.
///
/// One per app, like `DebugNetworkLog`, because the Dio clients that obey it
/// are built outside any widget. Screens take it as an optional
/// parameter (tests pass their own).
class DebugNetworkChaos extends ChangeNotifier {
  /// A chaos of its own, off, for a test or a screen given its own; the app
  /// uses [instance]. [random] picks the requests that lose their
  /// connection.
  DebugNetworkChaos({Random? random}) : _random = random ?? Random();

  static final DebugNetworkChaos instance = DebugNetworkChaos();

  final Random _random;
  DebugNetworkChaosSettings _settings = DebugNetworkChaosSettings.off;
  int _lastRuleId = 0;

  DebugNetworkChaosSettings get settings => _settings;

  /// Makes every request behave as on [preset]: replaces the delay, the
  /// global fault and the share of lost requests, and keeps the rules.
  void applyPreset(DebugNetworkPreset preset) => _update(
    _settings.copyWith(
      latency: preset.latency,
      globalFault: preset.fault,
      dropRate: preset.dropRate,
    ),
  );

  void setLatency(Duration latency) =>
      _update(_settings.copyWith(latency: latency));

  /// One of [DebugNetworkFault.globalFaults]: a mock response needs an
  /// endpoint and its body, so it is set per endpoint ([addMockRule]).
  void setGlobalFault(DebugNetworkFault fault) {
    if (!DebugNetworkFault.globalFaults.contains(fault)) {
      throw ArgumentError.value(
        fault,
        'fault',
        'is set per endpoint with addMockRule, not for every request',
      );
    }
    _update(_settings.copyWith(globalFault: fault));
  }

  /// Makes a share of the requests, picked at random, lose their
  /// connection: [rate] is from 0 (none) to 1 (all). They are not sent.
  void setDropRate(double rate) {
    if (!(rate >= 0 && rate <= 1)) {
      throw ArgumentError.value(rate, 'rate', 'is not from 0 to 1');
    }
    _update(_settings.copyWith(dropRate: rate));
  }

  /// Whether the request asked about now loses its connection.
  @meta.internal
  bool dropsRequest() {
    final rate = _settings.dropRate;
    return rate > 0 && _random.nextDouble() < rate;
  }

  /// Injects [fault] (offline, a timeout, a 401 or a 500) into the
  /// requests whose path contains [path], or is [path] with [isExactPath].
  /// A mock answer is added with [addMockRule].
  void addRule({
    required String path,
    required DebugNetworkFault fault,
    bool isExactPath = false,
  }) {
    if (fault == DebugNetworkFault.mockResponse) {
      throw ArgumentError.value(
        fault,
        'fault',
        'needs a status and a body: add it with addMockRule',
      );
    }
    if (fault == DebugNetworkFault.none) {
      throw ArgumentError.value(fault, 'fault', 'injects nothing');
    }
    _addRule(path: path, fault: fault, isExactPath: isExactPath);
  }

  /// Answers the requests whose path contains [path] (or is [path], with
  /// [isExactPath]) with [statusCode] and [body], without sending them.
  void addMockRule({
    required String path,
    int statusCode = 200,
    String body = '',
    bool isExactPath = false,
  }) => _addRule(
    path: path,
    fault: DebugNetworkFault.mockResponse,
    mockStatusCode: statusCode,
    mockBody: body,
    isExactPath: isExactPath,
  );

  void _addRule({
    required String path,
    required DebugNetworkFault fault,
    int mockStatusCode = 200,
    String mockBody = '',
    required bool isExactPath,
  }) {
    final trimmedPath = path.trim();
    // An empty path would never match a request.
    if (trimmedPath.isEmpty) {
      throw ArgumentError.value(path, 'path', 'is empty');
    }
    final rule = DebugEndpointRule(
      id: ++_lastRuleId,
      pathContains: trimmedPath,
      fault: fault,
      mockStatusCode: mockStatusCode,
      mockBody: mockBody,
      isExactPath: isExactPath,
    );
    _update(_settings.copyWith(rules: [..._settings.rules, rule]));
  }

  void removeRule(int ruleId) => _update(
    _settings.copyWith(
      rules: [
        for (final rule in _settings.rules)
          if (rule.id != ruleId) rule,
      ],
    ),
  );

  /// Fails the next request carrying the sign-in token with a 401, once.
  void armSessionExpiry() =>
      _update(_settings.copyWith(isSessionExpiryArmed: true));

  /// Returns true, and disarms it, when a session expiry was armed.
  bool takeArmedSessionExpiry() {
    if (!_settings.isSessionExpiryArmed) return false;
    _update(_settings.copyWith(isSessionExpiryArmed: false));
    return true;
  }

  void reset() => _update(DebugNetworkChaosSettings.off);

  void _update(DebugNetworkChaosSettings settings) {
    _settings = settings;
    notifyListeners();
  }
}
