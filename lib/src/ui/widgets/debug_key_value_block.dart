import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// [entries] as selectable `key: value` lines; "(none)" when empty.
class DebugKeyValueBlock extends StatelessWidget {
  const DebugKeyValueBlock({super.key, required this.entries});

  final Map<String, String> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const DkText(
        '(none)',
        color: DkTextColor.tertiary,
        style: DkTextStyle.caption,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in entries.entries)
          Padding(
            padding: EdgeInsets.symmetric(vertical: DkSpacing.space1),
            child: SelectableText.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${entry.key}: ',
                    style: DkTypography.labelMdSemiBold.copyWith(
                      color: DkColors.gray300,
                    ),
                  ),
                  TextSpan(
                    text: entry.value,
                    style: DkTypography.code.copyWith(color: DkColors.white),
                  ),
                ],
              ),
              contextMenuBuilder: debugPanelContextMenu,
            ),
          ),
      ],
    );
  }
}
