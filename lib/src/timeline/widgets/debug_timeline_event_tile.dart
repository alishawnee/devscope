import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// One step of the timeline: its icon, time, title and detail.
class DebugTimelineEventTile extends StatelessWidget {
  const DebugTimelineEventTile({super.key, required this.event});

  final DebugTimelineEvent event;

  @override
  Widget build(BuildContext context) {
    final time = event.at.toLocal().toIso8601String().split('T').last;
    return Padding(
      padding: DkSpacing.space2.verticalInsets,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(event.kind.icon, size: DkIconSize.sm, color: event.kind.color),
          DkSpacing.horizontalSpaceSm,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DkText(event.title, style: DkTextStyle.bodyMedium),
                if (event.detail case final detail?)
                  DkText(
                    detail,
                    color: DkTextColor.tertiary,
                    style: DkTextStyle.caption,
                  ),
              ],
            ),
          ),
          DkSpacing.horizontalSpaceSm,
          DkText(time, color: DkTextColor.tertiary, style: DkTextStyle.caption),
        ],
      ),
    );
  }
}

/// How the timeline shows a kind of step.
extension DebugTimelineEventKindLook on DebugTimelineEventKind {
  IconData get icon => switch (this) {
    DebugTimelineEventKind.screen => Icons.layers_outlined,
    DebugTimelineEventKind.tap => Icons.touch_app_outlined,
    DebugTimelineEventKind.network => Icons.swap_vert,
    DebugTimelineEventKind.error => Icons.error_outline,
    DebugTimelineEventKind.lifecycle => Icons.power_settings_new,
  };

  Color get color => switch (this) {
    DebugTimelineEventKind.screen => DkColors.info,
    DebugTimelineEventKind.tap => DkColors.accent,
    DebugTimelineEventKind.network => DkColors.success,
    DebugTimelineEventKind.error => DkColors.error,
    DebugTimelineEventKind.lifecycle => DkColors.gray500,
  };
}
