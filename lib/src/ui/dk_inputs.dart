// The kit's text field and chips.
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A labelled text field.
class DkTextField extends StatelessWidget {
  const DkTextField({
    super.key,
    this.controller,
    this.label,
    this.placeholder,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.keyboardType,
    this.prefixIcon,
    this.onChanged,
    this.textStyle,
    this.fillColor,
    this.textInputAction,
    this.isProse = false,
  });

  final TextEditingController? controller;
  final String? label;
  final String? placeholder;
  final String? errorText;
  final int? maxLines;
  final int? minLines;
  final TextInputType? keyboardType;
  final IconData? prefixIcon;
  final ValueChanged<String>? onChanged;
  final TextStyle? textStyle;
  final Color? fillColor;
  final TextInputAction? textInputAction;

  /// Whether sentences are typed here. Off, the keyboard corrects nothing:
  /// it would break a link, a key or the quotes of a JSON.
  final bool isProse;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    maxLines: maxLines,
    minLines: minLines,
    keyboardType: keyboardType,
    onChanged: onChanged,
    style: textStyle,
    textInputAction: textInputAction,
    autocorrect: isProse,
    smartDashesType: isProse ? null : SmartDashesType.disabled,
    smartQuotesType: isProse ? null : SmartQuotesType.disabled,
    contextMenuBuilder: debugPanelContextMenu,
    decoration: InputDecoration(
      filled: fillColor != null,
      fillColor: fillColor,
      labelText: label,
      hintText: placeholder,
      errorText: errorText,
      prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
      border: const OutlineInputBorder(borderRadius: DkRadius.lg),
    ),
  );
}

/// A selectable chip.
enum DkChipSize { small, medium }

class DkChip extends StatelessWidget {
  const DkChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.size = DkChipSize.medium,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final DkChipSize size;

  /// Selected: the yellow accent with black text, which stays readable (white
  /// on yellow does not); otherwise light text on dark gray.
  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: onTap == null ? null : (_) => onTap!(),
    selectedColor: DkColors.accent,
    backgroundColor: DkColors.gray900,
    checkmarkColor: DkColors.black,
    labelStyle: TextStyle(
      color: selected ? DkColors.black : DkColors.gray100,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
    ),
    side: BorderSide(color: selected ? DkColors.accent : DkColors.gray800),
    visualDensity: size == DkChipSize.small
        ? VisualDensity.compact
        : VisualDensity.standard,
  );
}
