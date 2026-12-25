import 'package:devscope/src/bug_report/debug_active_state_rows.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos_settings.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/chaos/debug_network_preset.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugActiveStateRows lists what the panel was faking', () {
    test('should say that the clock was moved', () {
      // Arrange

      // Act
      final rows = debugActiveStateRows(
        switchedEnvironment: null,
        chaosSettings: DebugNetworkChaosSettings.off,
        uiOverrides: DebugUiOverrides(repaintEverything: () {}),
        clockOffset: const Duration(days: 3),
      );

      // Assert
      expect(rows, {'App clock': '3 d ahead'});
    });

    test('should say that a weak device was simulated', () {
      // Arrange

      // Act
      final rows = debugActiveStateRows(
        switchedEnvironment: null,
        chaosSettings: DebugNetworkChaosSettings.off,
        uiOverrides: DebugUiOverrides(repaintEverything: () {}),
        slowdown: 4,
        hasLittleImageMemory: true,
      );

      // Assert
      expect(rows, {'Weak device': '4x slower, little memory for images'});
    });

    test('should say which version the app was given', () {
      // Arrange

      // Act
      final rows = debugActiveStateRows(
        switchedEnvironment: null,
        chaosSettings: DebugNetworkChaosSettings.off,
        uiOverrides: DebugUiOverrides(repaintEverything: () {}),
        pretendedVersion: '0.0.1',
      );

      // Assert
      expect(rows, {'App version': 'shown to the app as 0.0.1'});
    });

    test('should list the share of lost requests', () {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..applyPreset(DebugNetworkPreset.unstable);

      // Act
      final rows = debugActiveStateRows(
        switchedEnvironment: null,
        chaosSettings: chaos.settings,
        uiOverrides: DebugUiOverrides(repaintEverything: () {}),
      );

      // Assert
      expect(rows, {'Network chaos': 'delay 500 ms, 30% of requests lost'});
    });

    test('should be empty when nothing is faked', () {
      // Arrange

      // Act
      final rows = debugActiveStateRows(
        switchedEnvironment: null,
        chaosSettings: DebugNetworkChaosSettings.off,
        uiOverrides: DebugUiOverrides(repaintEverything: () {}),
      );

      // Assert
      expect(rows, isEmpty);
    });

    test(
      'should list the app rows, the environment, chaos and look overrides',
      () {
        // Arrange
        final chaos = DebugNetworkChaos()
          ..setLatency(const Duration(seconds: 2))
          ..setGlobalFault(DebugNetworkFault.serverError)
          ..addRule(path: '/v1/profile', fault: DebugNetworkFault.timeout);
        final uiOverrides = DebugUiOverrides(repaintEverything: () {})
          ..setTextScale(2)
          ..setForcedDirection(TextDirection.rtl);

        // Act
        final rows = debugActiveStateRows(
          appRows: const {'Mock data': 'on'},
          switchedEnvironment: 'staging',
          chaosSettings: chaos.settings,
          uiOverrides: uiOverrides,
        );

        // Assert
        expect(rows['Mock data'], 'on');
        expect(rows['Environment'], 'switched to staging');
        expect(
          rows['Network chaos'],
          'delay 2000 ms, every request 500, /v1/profile: Timeout',
        );
        expect(rows['Look overrides'], 'text scale 2.0x, right to left');
      },
    );
  });
}
