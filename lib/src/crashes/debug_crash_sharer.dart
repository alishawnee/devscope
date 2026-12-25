import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:share_plus/share_plus.dart';

/// The name of a shared crash, the same for every app.
const String debugCrashFileName = 'crash.txt';

/// Shares a crash as a text file through the share sheet.
///
/// [sharePositionOrigin] anchors the sheet to the tapped button on iPads and
/// Macs. On the web, where the browser cannot share files, it is
/// downloaded.
Future<void> shareDebugCrash(
  DebugCrash crash, {
  Rect? sharePositionOrigin,
}) async {
  await SharePlus.instance.share(
    ShareParams(
      subject: 'Crash: ${crash.errorType}',
      files: [
        XFile.fromData(
          Uint8List.fromList(utf8.encode(crash.toText())),
          mimeType: 'text/plain',
        ),
      ],
      fileNameOverrides: const [debugCrashFileName],
      sharePositionOrigin: sharePositionOrigin,
      downloadFallbackEnabled: true,
    ),
  );
}
