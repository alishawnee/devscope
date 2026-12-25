import 'dart:convert';

import 'package:devscope/src/network/export/debug_network_mock_file.dart';
import 'package:devscope/src/network/export/debug_share_or_report.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// Shares [call]'s answer as a mock endpoint file, or says in a toast why
/// it cannot be one. [sharePositionOrigin] anchors the sheet on iPads.
Future<void> shareDebugNetworkMockFileFrom(
  BuildContext context,
  DebugNetworkCall call, {
  Rect? sharePositionOrigin,
}) async {
  final file = debugMockFileFor(call);
  if (file == null) {
    DkToast.showError(
      context,
      'Only a part of this answer was kept, so it cannot be a mock.',
    );
    return;
  }
  await debugShareOrReport(
    context,
    failure: 'The mock file could not be shared',
    share: () => SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            utf8.encode(file.content),
            mimeType: 'application/yaml',
          ),
        ],
        fileNameOverrides: [file.name],
        sharePositionOrigin: sharePositionOrigin,
        downloadFallbackEnabled: true,
      ),
    ),
  );
}
