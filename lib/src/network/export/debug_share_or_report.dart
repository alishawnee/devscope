import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:flutter/widgets.dart';

/// Runs [share]. A failure (no share target, a platform error) is logged
/// and told in a toast as [failure] instead of escaping as an app crash.
Future<void> debugShareOrReport(
  BuildContext context, {
  required String failure,
  required Future<void> Function() share,
}) async {
  try {
    await share();
  } catch (error, stackTrace) {
    DebugKitRuntime.talker.error(failure, error, stackTrace);
    if (context.mounted) DkToast.showError(context, failure);
  }
}
