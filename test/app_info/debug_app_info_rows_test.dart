import 'package:devscope/src/app_info/debug_app_info_rows.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  group('debugAppInfoRows describes the running build', () {
    final packageInfo = PackageInfo(
      appName: 'Shop App',
      packageName: 'com.example.shop',
      version: '1.4.0',
      buildNumber: '312',
    );

    test('should list the version, build and environment', () {
      // Arrange

      // Act
      final rows = debugAppInfoRows(
        packageInfo: packageInfo,
        environment: const DebugKitEnvironmentInfo(
          name: 'staging',
          buildName: 'dev (UAT)',
          baseUrl: 'https://staging.example.com',
          isSwitched: true,
        ),
        dartVersion: '3.11.0 (stable) on "android_arm64"',
        gitCommit: 'abc1234',
        buildDate: '2026-12-08',
      );

      // Assert
      expect(rows['Version'], '1.4.0');
      expect(rows['Build number'], '312');
      expect(rows['Environment'], 'staging, switched');
      expect(rows['Build environment'], 'dev (UAT)');
      expect(rows['Base URL'], 'https://staging.example.com');
      expect(rows['Git commit'], 'abc1234');
      expect(rows['Dart'], '3.11.0');
    });

    test('should name the missing define when the commit was not passed', () {
      // Arrange

      // Act
      final rows = debugAppInfoRows(
        packageInfo: packageInfo,
        environment: const DebugKitEnvironmentInfo(name: 'dev'),
        dartVersion: '3.11.0',
        gitCommit: '',
        buildDate: '',
      );

      // Assert
      expect(rows['Git commit'], 'not set (GIT_COMMIT)');
      expect(rows['Build date'], 'not set (BUILD_DATE)');
    });
  });
}
