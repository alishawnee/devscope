import 'dart:convert';
import 'dart:typed_data';

import 'package:devscope/src/bug_report/debug_bug_report.dart';
import 'package:devscope/src/device/debug_device_rows.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugBugReport writes a masked summary', () {
    test('should hold the description, route, device and app', () {
      // Arrange
      final report = _reportWith(description: 'The balance stays empty');

      // Act
      final summary = report.toSummaryText();

      // Assert
      expect(summary, contains('The balance stays empty'));
      expect(summary, contains('Route: /accounts'));
      expect(summary, contains('System: android 15'));
      expect(summary, contains('Version: 1.4.0'));
    });

    test('should mask a phone number typed in the description', () {
      // Arrange
      final report = _reportWith(
        description: 'Transfer to +9647701234567 failed',
      );

      // Act
      final summary = report.toSummaryText();

      // Assert
      expect(summary, contains('****4567'));
      expect(summary, isNot(contains('+9647701234567')));
    });

    test('should say nothing was faked when the debug state is empty', () {
      // Arrange
      final report = _reportWith();

      // Act
      final summary = report.toSummaryText();

      // Assert
      expect(summary, contains('Nothing faked'));
    });

    test('should list the faked debug state', () {
      // Arrange
      final report = _reportWith(
        debugStateRows: const {'Network chaos': 'every request 500'},
      );

      // Act
      final summary = report.toSummaryText();

      // Assert
      expect(summary, contains('## Debug state (faked while reporting)'));
      expect(summary, contains('Network chaos: every request 500'));
    });

    test('should say so when there is no description', () {
      // Arrange
      final report = _reportWith(description: '   ');

      // Act
      final summary = report.toSummaryText();

      // Assert
      expect(summary, contains('(no description)'));
    });
  });

  group('DebugBugReport builds its files', () {
    test('should attach the summary, screenshot, logs and network calls', () {
      // Arrange
      final report = _reportWith(screenshotPng: Uint8List.fromList([1, 2, 3]));

      // Act
      final files = report.toFiles();

      // Assert
      expect(files.map((file) => file.name), [
        'bug-report.txt',
        'screenshot.png',
        'logs.txt',
        'network.har',
      ]);
    });

    test('should attach the recording as a GIF', () {
      // Arrange
      final report = DebugBugReport(
        description: '',
        createdAt: DateTime(2026, 12, 25),
        routeLocation: '/home',
        deviceRows: const {},
        appRows: const {},
        logLines: const [],
        networkCalls: const [],
        recordingGif: Uint8List.fromList([71, 73, 70]),
      );

      // Act
      final file = report.toFiles().singleWhere(
        (file) => file.name == 'recording.gif',
      );

      // Assert
      expect(file.mimeType, 'image/gif');
      expect(file.bytes, [71, 73, 70]);
    });

    test('should leave the screenshot out when there is none', () {
      // Arrange
      final report = _reportWith();

      // Act
      final files = report.toFiles();

      // Assert
      expect(files.map((file) => file.name), isNot(contains('screenshot.png')));
    });

    test('should keep only the last log lines', () {
      // Arrange
      final report = _reportWith(
        logLines: [for (var index = 0; index < 400; index++) 'line $index'],
      );

      // Act
      final logs = utf8.decode(
        report.toFiles().firstWhere((file) => file.name == 'logs.txt').bytes,
      );

      // Assert
      final lines = logs.split('\n');
      expect(lines, hasLength(DebugBugReport.maxLogLines));
      expect(lines.first, 'line 100');
      expect(lines.last, 'line 399');
    });

    test('should keep only the most recent network calls', () {
      // Arrange
      final report = _reportWith(
        networkCalls: [
          for (var index = 0; index < 60; index++)
            DebugNetworkCall(
              id: index,
              method: 'GET',
              url: 'https://api.example.com/v1/call/$index',
              requestHeaders: const {},
              requestBody: null,
              startedAt: DateTime(2026, 12, 8, 10, 0, index),
            ),
        ],
      );

      // Act
      final har = utf8.decode(
        report.toFiles().firstWhere((file) => file.name == 'network.har').bytes,
      );

      // Assert
      final entries =
          ((jsonDecode(har) as Map)['log'] as Map)['entries'] as List;
      expect(entries, hasLength(DebugBugReport.maxNetworkCalls));
    });
  });

  group('debugDeviceRows describes the device without an identifier', () {
    test('should list the system, screen, text scale, theme and language', () {
      // Arrange
      const mediaQuery = MediaQueryData(
        size: Size(390, 844),
        devicePixelRatio: 3,
        textScaler: TextScaler.linear(1.3),
        platformBrightness: Brightness.dark,
      );

      // Act
      final rows = debugDeviceRows(
        mediaQuery: mediaQuery,
        operatingSystem: 'ios',
        operatingSystemVersion: '26.1',
        appLocale: const Locale('ar'),
        appBrightness: Brightness.light,
      );

      // Assert
      expect(rows['System'], 'ios 26.1');
      expect(rows['Screen'], '390 × 844 logical pixels');
      expect(rows['Text scale'], '1.30');
      expect(rows['App theme'], 'light');
      expect(rows['Device theme'], 'dark');
      expect(rows['App language'], 'ar');
    });
  });
  group('the report carries the timeline and the app state', () {
    test('should add the timeline and state files when recorded', () {
      // Arrange
      final report = _reportWith(
        timelineLines: const ['10:00:00  [Taps] Tap: +9647701234567'],
        providerStateLines: const ['authSessionProvider: Data, 2 changes.'],
      );

      // Act
      final files = report.toFiles();

      // Assert
      final timelineFile = files.singleWhere(
        (file) => file.name == 'timeline.txt',
      );
      expect(
        utf8.decode(timelineFile.bytes),
        isNot(contains('+9647701234567')),
      );
      expect(files.map((file) => file.name), contains('state.txt'));
    });

    test('should keep the status of a state named like a secret', () {
      // Arrange
      final report = DebugBugReport(
        description: '',
        createdAt: DateTime(2026, 12, 9),
        routeLocation: '/home',
        deviceRows: const {},
        appRows: const {},
        logLines: const [],
        networkCalls: const [],
        providerStateLines: const [
          'AuthToken: Data, 5 changes',
          'call +9647701234567: Error, 1 changes',
        ],
      );

      // Act
      final file = report.toFiles().singleWhere(
        (file) => file.name == 'state.txt',
      );
      final text = utf8.decode(file.bytes);

      // Assert
      expect(text, contains('AuthToken: Data, 5 changes'));
      expect(text, contains('call ****4567: Error'));
    });

    test('should add the latest crashes when there are some', () {
      // Arrange
      final report = DebugBugReport(
        description: 'It closed',
        createdAt: DateTime(2026, 12, 9),
        routeLocation: '/home',
        deviceRows: const {},
        appRows: const {},
        logLines: const [],
        networkCalls: const [],
        crashTexts: const ['# Crash: StateError'],
      );

      // Act
      final files = report.toFiles();

      // Assert
      final crashFile = files.singleWhere((file) => file.name == 'crashes.txt');
      expect(utf8.decode(crashFile.bytes), contains('StateError'));
    });

    test('should leave out the timeline and state files when empty', () {
      // Arrange
      final report = _reportWith();

      // Act
      final files = report.toFiles();

      // Assert
      expect(
        files.map((file) => file.name),
        isNot(anyOf(contains('timeline.txt'), contains('state.txt'))),
      );
    });
  });

  group('the summary keeps the tester\'s own words', () {
    test('should keep a description that names a pin', () {
      // Arrange
      final report = _reportWith(
        description: 'Entered wrong pin: app froze, card 4111111111111111',
      );

      // Act
      final summary = report.toSummaryText();

      // Assert
      expect(summary, contains('Entered wrong pin: app froze, card ****1111'));
    });
  });
}

DebugBugReport _reportWith({
  String description = 'Something broke',
  Uint8List? screenshotPng,
  List<String> logLines = const ['first line'],
  List<DebugNetworkCall> networkCalls = const [],
  Map<String, String> debugStateRows = const {},
  List<String> timelineLines = const [],
  List<String> providerStateLines = const [],
}) {
  return DebugBugReport(
    timelineLines: timelineLines,
    providerStateLines: providerStateLines,
    description: description,
    createdAt: DateTime(2026, 12, 8, 10),
    routeLocation: '/accounts',
    deviceRows: const {'System': 'android 15'},
    appRows: const {'Version': '1.4.0'},
    logLines: logLines,
    networkCalls: networkCalls,
    screenshotPng: screenshotPng,
    debugStateRows: debugStateRows,
  );
}
