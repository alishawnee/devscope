import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// What an audit found, in a line over the bottom of the app that lets
/// touches through. Goes in the `Stack` over the app; [isRaised] leaves room
/// for another audit's banner below.
class DebugAuditBanner extends StatelessWidget {
  const DebugAuditBanner(this.text, {super.key, this.isRaised = false});

  final String text;
  final bool isRaised;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: DkSpacing.space4,
      right: DkSpacing.space4,
      bottom:
          MediaQuery.paddingOf(context).bottom +
          DkSpacing.space4 +
          (isRaised ? DkSpacing.space16 : 0),
      child: IgnorePointer(
        child: Material(
          color: DkColors.gray900.withValues(alpha: 0.85),
          borderRadius: DkRadius.lg,
          child: Padding(
            padding: DkSpacing.space2.allInsets,
            child: DkText(
              text,
              color: DkTextColor.primary,
              textAlign: TextAlign.center,
              style: DkTextStyle.caption,
            ),
          ),
        ),
      ),
    );
  }
}
