import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The size of the tinted square behind a tile's icon.
const double _iconBadgeSize = 48;

/// One square tile of the debug home: its icon on a square tinted with
/// [accentColor], its label, an optional live status in the top corner, and
/// a spinner while its action runs. Without [onTap] it is shown greyed out.

class DebugToolTile extends StatelessWidget {
  const DebugToolTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.statusLabel,
    this.isBusy = false,
    this.accentColor = DkColors.info,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? statusLabel;
  final bool isBusy;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onTap != null && !isBusy;
    final status = statusLabel;
    return Semantics(
      button: true,
      enabled: isEnabled,
      label: status == null ? label : '$label, $status',
      excludeSemantics: true,
      // The InkWell's own tap is left out with the rest: without this, a
      // screen reader could not open the tool.
      onTap: isEnabled ? onTap : null,
      child: Material(
        color: DkColors.gray900,
        borderRadius: DkRadius.lg,
        child: InkWell(
          borderRadius: DkRadius.lg,
          onTap: isEnabled ? onTap : null,
          child: Stack(
            // The tile's own size reaches the column, so a short label is
            // centered too.
            fit: StackFit.passthrough,
            children: [
              Padding(
                padding: DkSpacing.space2.allInsets,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      key: const ValueKey('debug-tool-icon-badge'),
                      width: _iconBadgeSize,
                      height: _iconBadgeSize,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (isEnabled ? accentColor : DkColors.gray600)
                            .withValues(alpha: 0.16),
                        borderRadius: DkRadius.lg,
                      ),
                      child: isBusy
                          ? SizedBox.square(
                              dimension: DkIconSize.sm,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: accentColor,
                              ),
                            )
                          : Icon(
                              icon,
                              size: DkIconSize.sm + DkSpacing.space1,
                              color: isEnabled ? accentColor : DkColors.gray600,
                            ),
                    ),
                    DkSpacing.verticalSpaceSm,
                    DkText(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      color: isEnabled
                          ? DkTextColor.primary
                          : DkTextColor.tertiary,
                      style: DkTextStyle.smallMedium,
                    ),
                  ],
                ),
              ),
              if (status != null)
                PositionedDirectional(
                  top: DkSpacing.space1,
                  end: DkSpacing.space1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: DkRadius.full,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: DkSpacing.space2,
                        vertical: DkSpacing.space0_5,
                      ),
                      child: DkText(
                        status,
                        customColor: DkColors.onColor(accentColor),
                        maxLines: 1,
                        style: DkTextStyle.caption,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ).withBorder(
      color: DkColors.gray800,
      width: DkBorderWidth.regular,
      radius: DkRadius.lg,
    );
  }
}
