import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// One piece of state in the State inspector: its name, status, change count
/// and the start of its value.
class DebugStateEntryTile extends StatelessWidget {
  const DebugStateEntryTile({
    super.key,
    required this.entry,
    required this.onTap,
  });

  final DebugStateEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = entry.status;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: DkSpacing.space2.verticalInsets,
        child: Row(
          children: [
            Icon(
              Icons.circle,
              size: DkSpacing.space3,
              color: debugStateStatusColor(status),
            ),
            DkSpacing.horizontalSpaceSm,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DkText(
                    entry.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.bodyMedium,
                  ),
                  DkText(
                    entry.latest?.summary ?? '',
                    color: DkTextColor.tertiary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
            DkSpacing.horizontalSpaceSm,
            DkText(
              '${status.label} · ${entry.updateCount}x',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          ],
        ),
      ),
    );
  }
}

Color debugStateStatusColor(DebugStateStatus status) => switch (status) {
  DebugStateStatus.data => DkColors.success,
  DebugStateStatus.loading => DkColors.warning,
  DebugStateStatus.error => DkColors.error,
  DebugStateStatus.disposed => DkColors.gray500,
};
