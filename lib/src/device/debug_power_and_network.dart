import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';

/// Reads the network and battery state for bug reports and the Device
/// tool: the connection types (no network name, address or carrier), the
/// battery level and whether it charges, and the battery saver. A value the
/// platform cannot give, or does not give within [timeout], reads
/// "unknown".
class DebugPowerAndNetworkReader {
  DebugPowerAndNetworkReader({
    Future<List<ConnectivityResult>> Function()? readConnectivity,
    Future<int> Function()? readBatteryLevel,
    Future<BatteryState> Function()? readBatteryState,
    Future<bool> Function()? readBatterySaver,
    this.timeout = defaultTimeout,
  }) : _readConnectivity =
           readConnectivity ?? (() => Connectivity().checkConnectivity()),
       _readBatteryLevel = readBatteryLevel ?? (() => Battery().batteryLevel),
       _readBatteryState = readBatteryState ?? (() => Battery().batteryState),
       _readBatterySaver =
           readBatterySaver ?? (() => Battery().isInBatterySaveMode);

  static const String unknown = 'unknown';

  /// How long each reading may take before it reads [unknown].
  static const Duration defaultTimeout = Duration(seconds: 2);

  final Future<List<ConnectivityResult>> Function() _readConnectivity;
  final Future<int> Function() _readBatteryLevel;
  final Future<BatteryState> Function() _readBatteryState;
  final Future<bool> Function() _readBatterySaver;
  final Duration timeout;

  /// `Network`, `Battery` and `Battery saver` rows.
  Future<Map<String, String>> readRows() async {
    final (connections, level, state, isSaving) = await (
      _readOrNull(_readConnectivity),
      _readOrNull(_readBatteryLevel),
      _readOrNull(_readBatteryState),
      _readOrNull(_readBatterySaver),
    ).wait;
    return {
      'Network': connections == null
          ? unknown
          : debugConnectionsLabel(connections),
      'Battery': debugBatteryLabel(level, state),
      'Battery saver': switch (isSaving) {
        true => 'on',
        false => 'off',
        null => unknown,
      },
    };
  }

  Future<T?> _readOrNull<T>(Future<T> Function() read) async {
    try {
      return await read().timeout(timeout);
    } catch (error, stackTrace) {
      // MissingPluginException, PlatformException, TimeoutException: a
      // simulator, a desktop or a test has no such value. Logged at debug
      // level, as the Device screen does, so a real failure stays visible.
      DebugKitRuntime.talker.debug(
        'Device: a power or network reading failed',
        error,
        stackTrace,
      );
      return null;
    }
  }
}

/// `Wi-Fi + VPN`, `Mobile data` or `Offline`.
String debugConnectionsLabel(List<ConnectivityResult> connections) {
  final names = [
    for (final connection in connections)
      if (connection != ConnectivityResult.none)
        switch (connection) {
          ConnectivityResult.wifi => 'Wi-Fi',
          ConnectivityResult.mobile => 'Mobile data',
          ConnectivityResult.ethernet => 'Ethernet',
          ConnectivityResult.vpn => 'VPN',
          ConnectivityResult.bluetooth => 'Bluetooth',
          _ => connection.name,
        },
  ];
  return names.isEmpty ? 'Offline' : names.join(' + ');
}

/// `78%, charging`, `100%, full` or `unknown`.
String debugBatteryLabel(int? level, BatteryState? state) {
  final stateLabel = switch (state) {
    BatteryState.charging => 'charging',
    BatteryState.full => 'full',
    BatteryState.discharging => 'on battery',
    BatteryState.connectedNotCharging => 'plugged in, not charging',
    _ => null,
  };
  // Some platforms answer -1 when they cannot read the level.
  final levelLabel = level == null || level < 0 ? null : '$level%';
  final parts = [?levelLabel, ?stateLabel];
  return parts.isEmpty ? DebugPowerAndNetworkReader.unknown : parts.join(', ');
}
