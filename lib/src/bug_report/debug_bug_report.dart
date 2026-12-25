import 'dart:convert';
import 'dart:typed_data';

import 'package:devscope/src/network/export/debug_network_har.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

/// One file of a bug report.
typedef DebugBugReportFile = ({String name, Uint8List bytes, String mimeType});

/// Everything a bug report holds. Every text in it is masked again when the
/// files are built, so nothing unmasked leaves the device.
class DebugBugReport {
  const DebugBugReport({
    required this.description,
    required this.createdAt,
    required this.routeLocation,
    required this.deviceRows,
    required this.appRows,
    required this.logLines,
    required this.networkCalls,
    this.screenshotPng,
    this.recordingGif,
    this.debugStateRows = const {},
    this.timelineLines = const [],
    this.providerStateLines = const [],
    this.crashTexts = const [],
  });

  /// The most recent log lines and calls a report carries.
  static const int maxLogLines = 300;
  static const int maxNetworkCalls = 50;

  final String description;
  final DateTime createdAt;
  final String routeLocation;
  final Map<String, String> deviceRows;
  final Map<String, String> appRows;

  /// Oldest first; only the last [maxLogLines] are kept.
  final List<String> logLines;

  /// Newest first; only the first [maxNetworkCalls] are kept.
  final List<DebugNetworkCall> networkCalls;
  final Uint8List? screenshotPng;

  /// The steps the tester recorded, as an animated GIF.
  final Uint8List? recordingGif;

  /// What the debug panel was faking (`debugActiveStateRows`); empty when
  /// nothing was.
  final Map<String, String> debugStateRows;

  /// What the tester did before reporting, oldest first.
  final List<String> timelineLines;

  /// Each piece of state's name and status when the report was made (no
  /// values).
  final List<String> providerStateLines;

  /// The latest crashes, each as text, newest first.
  final List<String> crashTexts;

  /// The summary: the description, the route, the device and the app.
  String toSummaryText({
    SensitiveDataRedactor redactor = SensitiveDataRedactor.standard,
  }) {
    String section(String title, Map<String, String> rows) => [
      '## $title',
      for (final row in rows.entries) '${row.key}: ${row.value}',
    ].join('\n');

    final trimmedDescription = description.trim();
    // The tester's own words stay (`wrong pin: app froze`); what they pasted
    // (a link, a JSON body, a header) is masked like a log.
    final maskedDescription = trimmedDescription.isEmpty
        ? '(no description)'
        : redactor.redactProse(trimmedDescription);
    final header = [
      '# Bug report',
      'Created: ${createdAt.toLocal()}',
      '',
      '## What happened',
    ].join('\n');
    final rest = redactor.redactText(
      [
        '',
        '## Screen',
        'Route: $routeLocation',
        '',
        section('Device', deviceRows),
        '',
        section('App', appRows),
        '',
        if (debugStateRows.isEmpty) ...[
          '## Debug state',
          'Nothing faked: no app test state, network chaos, switched '
              'environment, moved clock, look override or flag override.',
        ] else
          section('Debug state (faked while reporting)', debugStateRows),
      ].join('\n'),
    );
    return '$header\n$maskedDescription\n$rest';
  }

  /// The report's files: the summary, the screenshot and the recording
  /// (when there are), the timeline and the app state (when recorded), the last
  /// log lines and the last calls as a HAR.
  List<DebugBugReportFile> toFiles({
    SensitiveDataRedactor redactor = SensitiveDataRedactor.standard,
  }) {
    final keptLogLines = logLines.length > maxLogLines
        ? logLines.sublist(logLines.length - maxLogLines)
        : logLines;
    final keptCalls = networkCalls.take(maxNetworkCalls).toList();
    final screenshot = screenshotPng;
    final recording = recordingGif;
    return [
      (
        name: 'bug-report.txt',
        bytes: _utf8Bytes(toSummaryText(redactor: redactor)),
        mimeType: 'text/plain',
      ),
      if (screenshot != null)
        (name: 'screenshot.png', bytes: screenshot, mimeType: 'image/png'),
      if (recording != null)
        (name: 'recording.gif', bytes: recording, mimeType: 'image/gif'),
      if (timelineLines.isNotEmpty)
        (
          name: 'timeline.txt',
          bytes: _utf8Bytes(redactor.redactText(timelineLines.join('\n'))),
          mimeType: 'text/plain',
        ),
      if (providerStateLines.isNotEmpty)
        (
          name: 'state.txt',
          // Names and statuses, no values: `AuthToken: Data` is no secret.
          bytes: _utf8Bytes(
            redactor.redactPatterns(providerStateLines.join('\n')),
          ),
          mimeType: 'text/plain',
        ),
      if (crashTexts.isNotEmpty)
        (
          name: 'crashes.txt',
          bytes: _utf8Bytes(redactor.redactText(crashTexts.join('\n\n'))),
          mimeType: 'text/plain',
        ),
      (
        name: 'logs.txt',
        bytes: _utf8Bytes(
          keptLogLines.map(redactor.truncateAndMask).join('\n'),
        ),
        mimeType: 'text/plain',
      ),
      (
        name: 'network.har',
        bytes: _utf8Bytes(debugHarFor(keptCalls)),
        mimeType: 'application/json',
      ),
    ];
  }

  static Uint8List _utf8Bytes(String text) =>
      Uint8List.fromList(utf8.encode(text));
}
