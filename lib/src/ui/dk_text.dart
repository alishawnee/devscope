// Text in the kit's styles and colors.
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A text color of the kit's palette.
enum DkTextColor {
  primary(DkColors.white),
  secondary(DkColors.gray300),
  tertiary(DkColors.gray400),
  warning(DkColors.warning),
  error(DkColors.error);

  const DkTextColor(this.color);

  final Color color;
}

/// The kit's text styles, each with its text style and default color.
enum DkTextStyle {
  /// A page title.
  titleLg(TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),

  /// A section or card title.
  titleSm(TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
  body(TextStyle(fontSize: 14)),
  bodyMedium(TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
  smallMedium(TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
  caption(TextStyle(fontSize: 12), defaultColor: DkTextColor.secondary),
  label(
    TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.8),
    defaultColor: DkTextColor.secondary,
  ),
  code(DkTypography.code);

  const DkTextStyle(this.textStyle, {this.defaultColor = DkTextColor.primary});

  final TextStyle textStyle;

  /// The color of a [DkText] in this style that sets none.
  final DkTextColor defaultColor;
}

/// Text in one of the kit's styles: `DkText('Saved', style:
/// DkTextStyle.caption)`. Its color is [color], else the style's default;
/// [customColor], when set, wins over both.
class DkText extends StatelessWidget {
  const DkText(
    this.text, {
    super.key,
    this.style = DkTextStyle.body,
    this.color,
    this.customColor,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String text;
  final DkTextStyle style;

  /// [style]'s default color when null.
  final DkTextColor? color;

  /// Used instead of [color] when set.
  final Color? customColor;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: style.textStyle.copyWith(
        color: customColor ?? (color ?? style.defaultColor).color,
      ),
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
