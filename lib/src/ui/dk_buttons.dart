// The kit's buttons.
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A small icon button with a tooltip.
class DkIconButton extends StatelessWidget {
  const DkIconButton.sm({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.iconColor,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, size: DkIconSize.sm),
    color: iconColor,
    tooltip: tooltip,
    onPressed: onPressed,
  );
}

enum DkButtonSize { small, medium, large }

enum _DkButtonKind { primary, secondary, danger }

/// A full or fitted button, with a spinner while [isLoading].
class DkButton extends StatelessWidget {
  const DkButton.primary({
    super.key,
    required this.text,
    required this.onPressed,
    this.isFullWidth = false,
    this.isLoading = false,
    this.size = DkButtonSize.medium,
    this.icon,
  }) : _kind = _DkButtonKind.primary;

  const DkButton.secondary({
    super.key,
    required this.text,
    required this.onPressed,
    this.isFullWidth = false,
    this.isLoading = false,
    this.size = DkButtonSize.medium,
    this.icon,
  }) : _kind = _DkButtonKind.secondary;

  const DkButton.danger({
    super.key,
    required this.text,
    required this.onPressed,
    this.isFullWidth = false,
    this.isLoading = false,
    this.size = DkButtonSize.medium,
    this.icon,
  }) : _kind = _DkButtonKind.danger;

  final String text;
  final VoidCallback? onPressed;
  final bool isFullWidth;
  final bool isLoading;
  final DkButtonSize size;
  final IconData? icon;
  final _DkButtonKind _kind;

  @override
  Widget build(BuildContext context) {
    final height = switch (size) {
      DkButtonSize.small => 36.0,
      DkButtonSize.medium => 44.0,
      DkButtonSize.large => 52.0,
    };
    final background = switch (_kind) {
      _DkButtonKind.primary => DkColors.accent,
      _DkButtonKind.secondary => DkColors.gray800,
      _DkButtonKind.danger => DkColors.error,
    };
    final foreground = _kind == _DkButtonKind.primary
        ? DkColors.gray900
        : DkColors.white;
    final label = isLoading
        ? SizedBox.square(
            dimension: DkIconSize.sm,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: DkIconSize.sm),
                DkSpacing.horizontalSpaceSm,
              ],
              Flexible(child: Text(text, overflow: TextOverflow.ellipsis)),
            ],
          );
    final button = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        minimumSize: Size(0, height),
        shape: const RoundedRectangleBorder(borderRadius: DkRadius.lg),
      ),
      onPressed: isLoading ? null : onPressed,
      child: label,
    );
    return isFullWidth
        ? SizedBox(width: double.infinity, child: button)
        : button;
  }
}
