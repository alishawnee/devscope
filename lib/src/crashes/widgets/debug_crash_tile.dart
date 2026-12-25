import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// One crash in the list: its error type, message, screen and time.
class DebugCrashTile extends StatelessWidget {
  const DebugCrashTile({super.key, required this.crash, required this.onTap});

  final DebugCrash crash;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = [
      crash.at.toLocal().toString().split('.').first,
      crash.routeLocation,
      if (crash.occurrences > 1) '${crash.occurrences} times',
      if (crash.isFromPreviousRun) 'previous run',
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: DkSpacing.space2.verticalInsets,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.report_outlined,
              size: DkIconSize.sm,
              color: DkColors.error,
            ),
            DkSpacing.horizontalSpaceSm,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DkText(crash.errorType, style: DkTextStyle.bodyMedium),
                  DkText(
                    crash.message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.caption,
                  ),
                  DkText(
                    details,
                    color: DkTextColor.tertiary,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
