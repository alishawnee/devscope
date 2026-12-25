import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:devscope/src/device/debug_power_and_network.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('readRows describes the network and the battery', () {
    test('should list the connection, battery and saver', () async {
      // Arrange
      final reader = DebugPowerAndNetworkReader(
        readConnectivity: () async => [
          ConnectivityResult.wifi,
          ConnectivityResult.vpn,
        ],
        readBatteryLevel: () async => 78,
        readBatteryState: () async => BatteryState.charging,
        readBatterySaver: () async => false,
      );

      // Act
      final rows = await reader.readRows();

      // Assert
      expect(rows, {
        'Network': 'Wi-Fi + VPN',
        'Battery': '78%, charging',
        'Battery saver': 'off',
      });
    });

    test('should read unknown when the platform has no plugin', () async {
      // Arrange
      Future<Never> missingPlugin() async =>
          throw MissingPluginException('no battery');
      final reader = DebugPowerAndNetworkReader(
        readConnectivity: missingPlugin,
        readBatteryLevel: missingPlugin,
        readBatteryState: missingPlugin,
        readBatterySaver: missingPlugin,
      );

      // Act
      final rows = await reader.readRows();

      // Assert
      expect(rows.values, everyElement('unknown'));
    });

    test('should read unknown when a value takes too long', () async {
      // Arrange
      final reader = DebugPowerAndNetworkReader(
        readConnectivity: () => Completer<List<ConnectivityResult>>().future,
        readBatteryLevel: () async => 50,
        readBatteryState: () async => BatteryState.discharging,
        readBatterySaver: () async => true,
        timeout: const Duration(milliseconds: 10),
      );

      // Act
      final rows = await reader.readRows();

      // Assert
      expect(rows['Network'], 'unknown');
      expect(rows['Battery'], '50%, on battery');
      expect(rows['Battery saver'], 'on');
    });
  });

  group('debugConnectionsLabel names the connection', () {
    test('should say offline when there is no connection', () {
      // Arrange

      // Act
      final description = debugConnectionsLabel([ConnectivityResult.none]);

      // Assert
      expect(description, 'Offline');
    });

    test('should name mobile data', () {
      // Arrange

      // Act
      final description = debugConnectionsLabel([ConnectivityResult.mobile]);

      // Assert
      expect(description, 'Mobile data');
    });
  });

  group('debugBatteryLabel names the battery', () {
    test('should leave out a level the platform cannot read', () {
      // Arrange

      // Act
      final description = debugBatteryLabel(-1, BatteryState.full);

      // Assert
      expect(description, 'full');
    });

    test('should read unknown with no level and no state', () {
      // Arrange

      // Act
      final description = debugBatteryLabel(null, null);

      // Assert
      expect(description, 'unknown');
    });
  });
}
