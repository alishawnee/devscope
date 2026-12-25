import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:devscope/src/device/debug_device_identity.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugDeviceIdentity.of reads the model and the id', () {
    // Made with `fromMap`, as the plugin makes them: its mocks for tests are
    // missing or different in the oldest versions the kit allows.
    IosDeviceInfo iosInfo({
      String modelName = 'iPhone 15 Pro',
      String machine = 'iPhone16,1',
    }) => IosDeviceInfo.fromMap({
      'name': 'iPhone',
      'systemName': 'iOS',
      'systemVersion': '19.1',
      'model': 'iPhone',
      'modelName': modelName,
      'localizedModel': 'iPhone',
      'freeDiskSize': 1,
      'totalDiskSize': 2,
      'identifierForVendor': '3F2504E0-4F89',
      'isPhysicalDevice': true,
      'isiOSAppOnMac': false,
      'isiOSAppOnVision': false,
      'physicalRamSize': 1,
      'availableRamSize': 1,
      'utsname': {
        'sysname': 'Darwin',
        'nodename': 'iPhone',
        'release': '25',
        'version': '25',
        'machine': machine,
      },
    });

    test('should name an iPhone and give its vendor id', () {
      // Arrange
      final info = iosInfo();

      // Act
      final identity = DebugDeviceIdentity.of(info);

      // Assert
      expect(identity.rows, {
        'Model': 'iPhone 15 Pro',
        'Device ID': '3F2504E0-4F89',
      });
      expect(identity.modelRows, {'Model': 'iPhone 15 Pro'});
    });

    test('should give the code of an iPhone the plugin does not know', () {
      // Arrange
      final info = iosInfo(modelName: 'Unknown device', machine: 'iPhone19,5');

      // Act
      final identity = DebugDeviceIdentity.of(info);

      // Assert
      expect(identity.model, 'iPhone19,5');
    });

    test('should give the model alone for an Android emulator', () {
      // Arrange
      final info = AndroidDeviceInfo.fromMap({
        'version': {
          'codename': 'REL',
          'incremental': '1',
          'previewSdkInt': 0,
          'release': '16',
          'sdkInt': 36,
        },
        'board': 'goldfish',
        'bootloader': 'unknown',
        'brand': 'google',
        'device': 'emu64a',
        'display': 'sdk',
        'fingerprint': 'google/sdk',
        'hardware': 'ranchu',
        'host': 'host',
        'id': 'BP22',
        'manufacturer': 'Google',
        'model': 'Pixel 9',
        'product': 'sdk_gphone64',
        'name': 'Pixel 9',
        'tags': 'dev-keys',
        'time': 1,
        'type': 'userdebug',
        'isPhysicalDevice': false,
        'freeDiskSize': 1,
        'totalDiskSize': 2,
        // Up to 11.x.
        'serialNumber': 'unknown',
        'isLowRamDevice': false,
        'physicalRamSize': 1,
        'availableRamSize': 1,
      });

      // Act
      final rows = DebugDeviceIdentity.of(info).rows;

      // Assert
      expect(rows, {'Model': 'Google Pixel 9 (simulator)'});
    });

    for (final (manufacturer, model, expected) in [
      ('samsung', 'SM-S911B', 'samsung SM-S911B'),
      ('OnePlus', 'OnePlus 12', 'OnePlus 12'),
    ]) {
      test('should name $model of $manufacturer "$expected"', () {
        // Arrange

        // Act
        final label = debugAndroidModelLabel(manufacturer, model);

        // Assert
        expect(label, expected);
      });
    }
  });

  group('DebugDeviceIdentityReader never fails', () {
    test('should give no row without a plugin', () async {
      // Arrange
      final reader = DebugDeviceIdentityReader(
        read: () async => throw MissingPluginException('no device info'),
      );

      // Act
      final identity = await reader.read();

      // Assert
      expect(identity.rows, isEmpty);
    });

    test('should give no row when the platform does not answer', () async {
      // Arrange
      final reader = DebugDeviceIdentityReader(
        read: () => Completer<DebugDeviceIdentity>().future,
        timeout: const Duration(milliseconds: 10),
      );

      // Act
      final identity = await reader.read();

      // Assert
      expect(identity.rows, isEmpty);
    });
  });
}
