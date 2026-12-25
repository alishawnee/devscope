import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:devscope/devscope.dart';
import 'package:devscope/src/bug_report/debug_bug_report.dart';
import 'package:devscope/src/bug_report/debug_bug_report_builder.dart';
import 'package:devscope/src/bug_report/debug_bug_report_screen.dart';
import 'package:devscope/src/bug_report/widgets/debug_screenshot_annotation_card.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/device/debug_device_identity.dart';
import 'package:devscope/src/device/debug_power_and_network.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../utils/test_app.dart';

void main() {
  setUp(
    () => PackageInfo.setMockInitialValues(
      appName: 'Shop',
      packageName: 'com.example.shop',
      version: '1.4.0',
      buildNumber: '15',
      buildSignature: '',
    ),
  );

  Future<void> pumpScreen(
    WidgetTester tester, {
    DebugPanelSnapshot? snapshot,
    Future<void> Function(DebugBugReport report)? share,
    DebugTimeline? timeline,
    DebugStateLog? stateLog,
    DebugCrashStore? crashStore,
  }) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
      ..info('opened accounts');
    await tester.pumpWidget(
      TestApp(
        home: DebugBugReportScreen(
          builder: DebugBugReportBuilder(
            networkLog: DebugNetworkLog(),
            talker: talker,
            timeline: timeline ?? DebugTimeline(),
            stateLog: stateLog ?? DebugStateLog(),
            crashStore: crashStore ?? DebugCrashStore(),
          ),
          snapshot:
              snapshot ??
              DebugPanelSnapshot(
                capturedAt: DateTime(2026, 12, 8),
                routeLocation: '/accounts',
              ),
          share: share ?? (_) async {},
          identityReader: DebugDeviceIdentityReader(
            read: () async => const DebugDeviceIdentity(
              model: 'iPhone 15 Pro',
              vendorId: '3F2504E0-4F89',
            ),
          ),
          powerAndNetworkReader: DebugPowerAndNetworkReader(
            readConnectivity: () async => [ConnectivityResult.mobile],
            readBatteryLevel: () async => 41,
            readBatteryState: () async => BatteryState.discharging,
            readBatterySaver: () async => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('the bug report screen collects and shares a report', () {
    testWidgets('should explain how to get a screenshot when there is none', (
      tester,
    ) async {
      // Arrange

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.textContaining('No screenshot.'), findsOneWidget);
      expect(find.byType(DebugScreenshotAnnotationCard), findsNothing);
    });

    testWidgets('should show the screenshot card when there is a screenshot', (
      tester,
    ) async {
      // Arrange
      final screenshot = await tester.runAsync(
        () => createTestImage(width: 40, height: 80),
      );

      // Act
      await pumpScreen(
        tester,
        snapshot: DebugPanelSnapshot(
          capturedAt: DateTime(2026, 12, 8),
          routeLocation: '/accounts',
          screenshot: screenshot,
        ),
      );

      // Assert
      expect(find.byType(DebugScreenshotAnnotationCard), findsOneWidget);
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);
    });

    testWidgets('should name every file the report carries', (tester) async {
      // Arrange
      final timeline = DebugTimeline()
        ..record(DebugTimelineEventKind.screen, 'Open /accounts');
      final stateLog = DebugStateLog()
        ..recordValue(Object(), label: 'AccountsBloc', value: 'loaded');
      final sharedReports = <DebugBugReport>[];
      await pumpScreen(
        tester,
        timeline: timeline,
        stateLog: stateLog,
        share: (report) async => sharedReports.add(report),
      );

      // Act
      await tester.tap(find.text('Share report'));
      await tester.pumpAndSettle();

      // Assert
      expect(sharedReports.single.deviceRows['Model'], 'iPhone 15 Pro');
      expect(sharedReports.single.deviceRows, isNot(contains('Device ID')));
      for (final file in sharedReports.single.toFiles()) {
        expect(find.textContaining('${file.name}: '), findsOneWidget);
      }
      expect(find.textContaining('timeline.txt: '), findsOneWidget);
      expect(find.textContaining('state.txt: '), findsOneWidget);
      expect(find.textContaining('crashes.txt: '), findsNothing);
    });

    testWidgets('should share a report with the description, route and logs', (
      tester,
    ) async {
      // Arrange
      final sharedReports = <DebugBugReport>[];
      await pumpScreen(
        tester,
        share: (report) async => sharedReports.add(report),
      );
      await tester.enterText(find.byType(TextField), 'The balance stays empty');

      // Act
      await tester.tap(find.text('Share report'));
      await tester.pumpAndSettle();

      // Assert
      final report = sharedReports.single;
      expect(report.description, 'The balance stays empty');
      expect(report.routeLocation, '/accounts');
      expect(report.logLines.single, contains('opened accounts'));
      expect(report.appRows['Version'], '1.4.0');
      expect(report.screenshotPng, isNull);
    });

    testWidgets('should leave the screenshot out when screenshots are off', (
      tester,
    ) async {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          capturesScreenshots: false,
        ),
      );
      addTearDown(DevScope.reset);
      final sharedReports = <DebugBugReport>[];
      final screenshot = await tester.runAsync(
        () => createTestImage(width: 40, height: 80),
      );
      await pumpScreen(
        tester,
        snapshot: DebugPanelSnapshot(
          capturedAt: DateTime(2026, 12, 8),
          routeLocation: '/accounts',
          screenshot: screenshot,
        ),
        share: (report) async => sharedReports.add(report),
      );

      // Act
      await tester.tap(find.text('Share report'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugScreenshotAnnotationCard), findsNothing);
      expect(find.textContaining('No screenshot.'), findsNothing);
      expect(find.text('screenshot.png'), findsNothing);
      expect(sharedReports.single.screenshotPng, isNull);
    });

    testWidgets('should add the network and battery to the device rows', (
      tester,
    ) async {
      // Arrange
      final sharedReports = <DebugBugReport>[];
      await pumpScreen(
        tester,
        share: (report) async => sharedReports.add(report),
      );

      // Act
      await tester.tap(find.text('Share report'));
      await tester.pumpAndSettle();

      // Assert
      final deviceRows = sharedReports.single.deviceRows;
      expect(deviceRows['Network'], 'Mobile data');
      expect(deviceRows['Battery'], '41%, on battery');
      expect(deviceRows['Battery saver'], 'on');
    });
  });
}
