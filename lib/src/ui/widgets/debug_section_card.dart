import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A titled card of a debug page: an icon, a title, an optional [trailing]
/// action, and [child] below.
class DebugSectionCard extends StatelessWidget {
  const DebugSectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.child,
    this.trailing = const SizedBox.shrink(),
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final Widget trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(DkSpacing.space4),
      decoration: BoxDecoration(
        color: DkColors.gray900,
        borderRadius: DkRadius.lg,
        border: Border.all(color: DkColors.gray800),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor),
              DkSpacing.horizontalSpaceSm,
              Expanded(child: DkText(title, style: DkTextStyle.titleSm)),
              trailing,
            ],
          ),
          DkSpacing.verticalSpaceMd,
          child,
        ],
      ),
    );
  }
}
