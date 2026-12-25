import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A debug-only yes or no sheet. Pops with `true` on confirm, or `null` on
/// cancel.
class DebugConfirmSheet extends StatelessWidget {
  const DebugConfirmSheet({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: DkSpacing.bottomSheetPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const DkBottomSheetDragHandle(),
            DkSpacing.verticalSpaceMd,
            DkText(
              title,
              color: DkTextColor.primary,
              style: DkTextStyle.titleLg,
            ),
            DkSpacing.verticalSpaceMd,
            DkText(
              message,
              color: DkTextColor.secondary,
              style: DkTextStyle.body,
            ),
            DkSpacing.verticalSpaceMd,
            Row(
              children: [
                Expanded(
                  child: DkButton.secondary(
                    text: 'Cancel',
                    size: DkButtonSize.large,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                DkSpacing.horizontalSpaceMd,
                Expanded(
                  child: DkButton.danger(
                    text: confirmLabel,
                    size: DkButtonSize.large,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
