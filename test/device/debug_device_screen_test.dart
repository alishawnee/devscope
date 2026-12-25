import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:devscope/src/device/debug_device_identity.dart';
import 'package:devscope/src/device/debug_device_screen.dart';
import 'package:devscope/src/device/debug_power_and_network.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';
import '../utils/test_logger.dart';

void main() {
  setUpAll(initTestLogger);

  group('the device screen reads the permissions after it is built', () {
    testWidgets(
      'should list each permission and the network and battery without changing a provider during the build',
      (tester) async {
        // Arrange
        tester.view
          ..physicalSize = const Size(390, 4000)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // The permission plugin answers every status check with granted (1).
        const permissionChannel = MethodChannel(
          'flutter.baseflow.com/permissions/methods',
        );
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(
          permissionChannel,
          (call) async => call.method == 'checkPermissionStatus' ? 1 : null,
        );
        addTearDown(
          () => messenger.setMockMethodCallHandler(permissionChannel, null),
        );

        // Act
        await tester.pumpWidget(
          TestApp(
            home: DebugDeviceScreen(
              identityReader: DebugDeviceIdentityReader(
                read: () async => const DebugDeviceIdentity(
                  model: 'iPhone 15 Pro',
                  vendorId: '3F2504E0-4F89',
                ),
              ),
              powerAndNetworkReader: DebugPowerAndNetworkReader(
                readConnectivity: () async => [ConnectivityResult.wifi],
                readBatteryLevel: () async => 90,
                readBatteryState: () async => BatteryState.full,
                readBatterySaver: () async => false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Assert
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Camera: granted'), findsOneWidget);
        expect(find.text('Loading…'), findsNothing);
        expect(find.textContaining('Wi-Fi'), findsOneWidget);
        expect(find.textContaining('90%, full'), findsOneWidget);
        expect(find.textContaining('iPhone 15 Pro'), findsOneWidget);
        expect(find.textContaining('3F2504E0-4F89'), findsOneWidget);

        // Act
        var copiedText = '';
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = '${(call.arguments as Map)['text']}';
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await tester.tap(find.byTooltip('Copy the device info'));
        await tester.pumpAndSettle();

        // Assert
        final lines = copiedText.split('\n');
        expect(lines, contains('Model: iPhone 15 Pro'));
        expect(lines, contains('Device ID: 3F2504E0-4F89'));
        expect(lines, contains('Battery: 90%, full'));
      },
    );

    testWidgets('should wait for the battery before it copies', (tester) async {
      // Arrange
      final battery = Completer<int>();
      var copiedText = '';
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = '${(call.arguments as Map)['text']}';
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(
        TestApp(
          home: DebugDeviceScreen(
            identityReader: DebugDeviceIdentityReader(
              read: () async => const DebugDeviceIdentity(),
            ),
            powerAndNetworkReader: DebugPowerAndNetworkReader(
              readConnectivity: () async => [ConnectivityResult.wifi],
              readBatteryLevel: () => battery.future,
              readBatteryState: () async => BatteryState.full,
              readBatterySaver: () async => false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Act
      await tester.tap(find.byTooltip('Copy the device info'));
      await tester.pump();
      final copiedBefore = copiedText;
      battery.complete(41);
      await tester.pumpAndSettle();

      // Assert
      expect(copiedBefore, isEmpty);
      expect(copiedText, contains('Battery: 41%, full'));
    });
  });
}
