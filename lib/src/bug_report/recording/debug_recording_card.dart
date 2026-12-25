import 'package:devscope/src/bug_report/recording/debug_screen_recorder.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The bug report's recording: how to make one, then the recording itself,
/// to watch before it is shared.
class DebugRecordingCard extends StatelessWidget {
  const DebugRecordingCard({
    super.key,
    required this.recorder,
    required this.canRecord,
    required this.onRecord,
  });

  final DebugScreenRecorder recorder;

  /// Whether the app has what is recorded (`canRecordDebugApp`).
  final bool canRecord;

  /// Starts recording and goes back to the app.
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) {
    final recording = recorder.recording;
    return DebugSectionCard(
      title: 'Recording',
      icon: Icons.videocam_outlined,
      iconColor: DkColors.error,
      trailing: recording == null
          ? const SizedBox.shrink()
          : DkIconButton.sm(
              icon: Icons.delete_outline,
              tooltip: 'Remove the recording',
              iconColor: DkColors.white,
              onPressed: recorder.clear,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (recorder.isRecording) ...[
            DkText(
              recorder.isFull
                  ? 'It is full, at '
                        '${debugRecordingTime(recorder.elapsed)}: nothing '
                        'more is recorded.'
                  : 'Paused at ${debugRecordingTime(recorder.elapsed)} while '
                        'the panel is open. It goes on when the panel closes.',
              style: DkTextStyle.caption,
            ),
            DkSpacing.verticalSpaceMd,
            DkButton.primary(
              text: 'Stop and attach it',
              isFullWidth: true,
              onPressed: recorder.stop,
            ),
          ] else if (recording != null) ...[
            Center(
              child: FractionallySizedBox(
                widthFactor: 0.6,
                child: Image.memory(recording.gif, gaplessPlayback: true),
              ),
            ),
            DkSpacing.verticalSpaceSm,
            DkText(
              '${recording.summary}. Not masked: watch it before you share '
              'it.',
              color: DkTextColor.warning,
              textAlign: TextAlign.center,
              style: DkTextStyle.caption,
            ),
            DkSpacing.verticalSpaceMd,
            DkButton.secondary(
              text: 'Record again',
              isFullWidth: true,
              onPressed: canRecord ? onRecord : null,
            ),
          ] else if (canRecord) ...[
            const DkText(
              'Show the steps instead of writing them, up to a minute. The '
              'panel closes; tap the red button to stop. Everything on the '
              'screen is in it, not masked, a PIN typed on the app\'s own '
              'keypad too: use a test account.',
              style: DkTextStyle.caption,
            ),
            DkSpacing.verticalSpaceMd,
            DkButton.secondary(
              text: 'Record the steps',
              icon: Icons.fiber_manual_record,
              isFullWidth: true,
              onPressed: onRecord,
            ),
          ] else
            const DkText(
              'Recording needs devScopeBuilder in the app (see the setup '
              'guide).',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
        ],
      ),
    );
  }
}
