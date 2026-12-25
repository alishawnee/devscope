import 'package:devscope/src/device/debug_system_rows.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  group('the device rows describe the system and screen', () {
    test('should list the system, processors and device language', () {
      // Arrange

      // Act
      final rows = debugSystemRows(
        operatingSystem: 'android',
        operatingSystemVersion: '15',
        processorCount: 8,
        platformLocale: 'ar_IQ',
        dartVersion: '3.11.0 (stable)',
      );

      // Assert
      expect(rows['System'], 'android');
      expect(rows['Processors'], '8');
      expect(rows['Device language'], 'ar_IQ');
      expect(rows['Dart'], '3.11.0');
    });

    test('should describe the safe area and the accessibility settings', () {
      // Arrange
      const mediaQuery = MediaQueryData(
        padding: EdgeInsets.only(top: 47, bottom: 34),
        boldText: true,
      );

      // Act
      final rows = debugScreenDetailRows(mediaQuery);

      // Assert
      expect(rows['Safe area'], 'top 47, bottom 34, left 0, right 0');
      expect(rows['Bold text'], 'on');
      expect(rows['High contrast'], 'off');
    });

    test('should explain a permission denied for good', () {
      // Arrange

      // Act
      final label = debugPermissionLabel(PermissionStatus.permanentlyDenied);

      // Assert
      expect(label, 'denied for good (settings only)');
    });
  });
}
