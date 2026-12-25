import 'package:devscope/devscope.dart';
import 'package:devscope/src/home/widgets/debug_build_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../utils/test_app.dart';

void main() {
  tearDown(DevScope.reset);

  group('DebugBuildHeader names the build under test', () {
    testWidgets('should show an unknown environment when its callback throws', (
      tester,
    ) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DevScope.configure(
        DevScopeConfig(
          talker: talker,
          environment: () => throw StateError('not ready'),
        ),
      );

      // Act
      await tester.pumpWidget(const TestApp(home: DebugBuildHeader()));
      await tester.pump();

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.textContaining('unknown (see Logs)'), findsOneWidget);
    });

    testWidgets('should show the version, build number and environment', (
      tester,
    ) async {
      // Arrange
      final packageInfo = PackageInfo(
        appName: 'Shop App',
        packageName: 'com.example.shop',
        version: '1.4.0',
        buildNumber: '312',
      );
      DevScope.configure(
        DevScopeConfig(
          environment: () => const DebugKitEnvironmentInfo(
            name: 'dev (UAT)',
            isSwitched: true,
          ),
        ),
      );

      // Act
      await tester.pumpWidget(
        TestApp(home: DebugBuildHeader(packageInfo: Future.value(packageInfo))),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('v1.4.0 (312)'), findsOneWidget);
      expect(find.textContaining('dev (UAT), switched'), findsOneWidget);
    });
  });
}
