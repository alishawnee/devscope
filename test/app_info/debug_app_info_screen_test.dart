import 'package:devscope/devscope.dart';
import 'package:devscope/src/app_info/debug_app_info_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../utils/test_app.dart';

void main() {
  late List<String> copiedTexts;

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Shop App',
      packageName: 'com.example.shop',
      version: '1.4.0',
      buildNumber: '312',
      buildSignature: '',
    );
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        environment: () => const DebugKitEnvironmentInfo(
          name: 'staging',
          baseUrl: 'https://staging.example.com',
          isSwitched: true,
        ),
      ),
    );
    copiedTexts = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedTexts.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    DevScope.reset();
  });

  group('DebugAppInfoScreen shows the running build', () {
    testWidgets('should list the version, build and configured environment', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(const TestApp(home: DebugAppInfoScreen()));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('Shop App'), findsOneWidget);
      expect(find.textContaining('1.4.0'), findsOneWidget);
      expect(find.textContaining('312'), findsOneWidget);
      expect(find.textContaining('staging, switched'), findsOneWidget);
      expect(
        find.textContaining('https://staging.example.com'),
        findsOneWidget,
      );
    });

    testWidgets(
      'should show no rows and disable copying before the package info is read',
      (tester) async {
        // Arrange

        // Act
        await tester.pumpWidget(const TestApp(home: DebugAppInfoScreen()));

        // Assert
        expect(find.text('(none)'), findsOneWidget);
        final copyButton = tester.widget<IconButton>(
          find.widgetWithIcon(IconButton, Icons.copy_all_rounded),
        );
        expect(copyButton.onPressed, isNull);
        await tester.pumpAndSettle();
      },
    );
  });

  testWidgets('should say so when the version cannot be read', (tester) async {
    // Act
    await tester.pumpWidget(
      TestApp(
        home: DebugAppInfoScreen(
          readPackageInfo: () async => throw StateError('no plugin'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Assert
    expect(tester.takeException(), isNull);
    expect(find.textContaining('could not be read'), findsOneWidget);
  });

  group('DebugAppInfoScreen copies the app info', () {
    testWidgets('should copy every row as key: value lines and confirm it', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(const TestApp(home: DebugAppInfoScreen()));
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.byTooltip('Copy app info'));
      await tester.pump();

      // Assert
      expect(copiedTexts, hasLength(1));
      final lines = copiedTexts.single.split('\n');
      expect(lines, contains('App: Shop App'));
      expect(lines, contains('Version: 1.4.0'));
      expect(lines, contains('Build number: 312'));
      expect(lines, contains('Environment: staging, switched'));
      expect(lines, contains('Base URL: https://staging.example.com'));
      expect(find.text('App info copied'), findsOneWidget);
    });
  });
}
