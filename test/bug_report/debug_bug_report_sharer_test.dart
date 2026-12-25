import 'dart:io';

import 'package:devscope/src/bug_report/debug_bug_report.dart';
import 'package:devscope/src/bug_report/debug_bug_report_sharer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/fake_share_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeShareSheet shareSheet;

  setUp(() => shareSheet = FakeShareSheet.install());
  tearDown(() => shareSheet.uninstall());

  group('shareDebugBugReport', () {
    test('should share the summary as the text with a subject', () async {
      // Arrange
      final report = _report();

      // Act
      await shareDebugBugReport(report);

      // Assert
      final arguments = shareSheet.sharedArguments.single;
      expect(arguments['subject'], 'Bug report');
      expect(arguments['text'], report.toSummaryText());
    });

    test('should attach every report file under its own name', () async {
      // Arrange
      final report = _report(
        screenshotPng: Uint8List.fromList([1, 2, 3]),
        timelineLines: const ['tap Transfer'],
      );

      // Act
      await shareDebugBugReport(report);

      // Assert
      final arguments = shareSheet.sharedArguments.single;
      final paths = [
        for (final path in arguments['paths'] as List<Object?>) path! as String,
      ];
      expect(paths.map((path) => path.split('/').last), [
        for (final file in report.toFiles()) file.name,
      ]);
      expect(File(paths[1]).readAsBytesSync(), [1, 2, 3]);
    });

    test('should write the masked log lines into logs.txt', () async {
      // Arrange
      final report = _report(logLines: const ['card 4111111111111111 used']);

      // Act
      await shareDebugBugReport(report);

      // Assert
      final paths = shareSheet.sharedArguments.single['paths'] as List<Object?>;
      final logsPath = paths.cast<String>().singleWhere(
        (path) => path.endsWith('/logs.txt'),
      );
      final logs = File(logsPath).readAsStringSync();
      expect(logs, isNot(contains('4111111111111111')));
      expect(logs, contains('1111'));
    });

    test('should anchor the share sheet to the given origin', () async {
      // Arrange
      const origin = Rect.fromLTWH(10, 20, 30, 40);

      // Act
      await shareDebugBugReport(_report(), sharePositionOrigin: origin);

      // Assert
      final arguments = shareSheet.sharedArguments.single;
      expect(arguments['originX'], 10);
      expect(arguments['originY'], 20);
      expect(arguments['originWidth'], 30);
      expect(arguments['originHeight'], 40);
    });

    test('should let a share sheet failure reach the caller', () async {
      // Arrange
      shareSheet.error = PlatformException(code: 'no_activity');

      // Act
      final sharing = shareDebugBugReport(_report());

      // Assert
      await expectLater(sharing, throwsA(isA<PlatformException>()));
    });
  });
}

DebugBugReport _report({
  Uint8List? screenshotPng,
  List<String> logLines = const ['first line'],
  List<String> timelineLines = const [],
}) => DebugBugReport(
  description: 'The balance stays empty',
  createdAt: DateTime(2026, 12, 8, 10),
  routeLocation: '/accounts',
  deviceRows: const {'System': 'android 15'},
  appRows: const {'Version': '1.4.0'},
  logLines: logLines,
  networkCalls: const [],
  screenshotPng: screenshotPng,
  timelineLines: timelineLines,
);
