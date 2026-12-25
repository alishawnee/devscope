import 'dart:ui';

import 'package:devscope/src/bug_report/debug_bug_report.dart';
import 'package:share_plus/share_plus.dart';

/// Hands the report's files to the share sheet (mail, chat, a ticket
/// attachment). No credential is kept in the app: the tester picks where it
/// goes.
///
/// [sharePositionOrigin] anchors the sheet to the tapped button on iPads and
/// Macs. On the web, where the browser cannot share files, they are
/// downloaded.
Future<void> shareDebugBugReport(
  DebugBugReport report, {
  Rect? sharePositionOrigin,
}) async {
  final files = report.toFiles();
  await SharePlus.instance.share(
    ShareParams(
      subject: 'Bug report',
      text: report.toSummaryText(),
      files: [
        for (final file in files)
          XFile.fromData(file.bytes, mimeType: file.mimeType),
      ],
      fileNameOverrides: [for (final file in files) file.name],
      sharePositionOrigin: sharePositionOrigin,
      downloadFallbackEnabled: true,
    ),
  );
}
