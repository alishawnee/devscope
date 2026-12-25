import 'dart:convert';

import 'package:devscope/src/network/export/debug_network_har.dart';
import 'package:devscope/src/network/export/debug_share_or_report.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// The name of a shared network log, the same for every app.
const String debugNetworkHarFileName = 'network.har';

/// Hands [calls] to the share sheet as a `.har` file. The calls are already
/// masked, so the file holds no secret or full personal identifier.
///
/// [sharePositionOrigin] anchors the sheet to the tapped button on iPads and
/// Macs. On the web, where the browser cannot share files, it is
/// downloaded.
Future<void> shareDebugNetworkHar(
  List<DebugNetworkCall> calls, {
  Rect? sharePositionOrigin,
}) async {
  final harBytes = utf8.encode(debugHarFor(calls));
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(harBytes, mimeType: 'application/json')],
      fileNameOverrides: [debugNetworkHarFileName],
      sharePositionOrigin: sharePositionOrigin,
      downloadFallbackEnabled: true,
    ),
  );
}

/// Shares [calls] from a network screen, like the crash and bug report
/// shares: a failure (no share target, a platform error) is logged and told
/// in a toast instead of escaping as an app crash.
Future<void> shareDebugNetworkHarFrom(
  BuildContext context,
  List<DebugNetworkCall> calls, {
  Rect? sharePositionOrigin,
}) => debugShareOrReport(
  context,
  failure: 'The network log could not be shared',
  share: () =>
      shareDebugNetworkHar(calls, sharePositionOrigin: sharePositionOrigin),
);
