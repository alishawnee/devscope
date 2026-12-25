import 'package:devscope/src/restart/debug_app_restart.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Starts the app again after a tool changed what it starts from: in place
/// when the app can ([DebugAppRestart.isHandled]), else by asking the
/// tester to close it and open it again.
class DebugRestartPrompt extends StatelessWidget {
  const DebugRestartPrompt({
    super.key,
    required this.restart,
    required this.closeApp,
    required this.reason,
  });

  final DebugAppRestart restart;

  /// Ends the app; null where it cannot (the web).
  final VoidCallback? closeApp;

  /// Why the app must start again, as in "until then [reason]".
  final String reason;

  @override
  Widget build(BuildContext context) {
    if (restart.isHandled) {
      return DkButton.secondary(
        text: 'Restart the app',
        isFullWidth: true,
        onPressed: restart.restart,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DkText(
          'Close the app and open it again: until then $reason.',
          style: DkTextStyle.body,
        ),
        if (closeApp != null) ...[
          DkSpacing.verticalSpaceMd,
          DkButton.secondary(
            text: 'Close the app',
            isFullWidth: true,
            onPressed: closeApp,
          ),
        ],
      ],
    );
  }
}
