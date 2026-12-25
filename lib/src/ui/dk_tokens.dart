// Spacing, colors, sizes, the panel's theme and its code text style.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Spacing values and spacers (4 px grid).
abstract final class DkSpacing {
  static const double space0_5 = 2;
  static const double space1 = 4;
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space6 = 24;
  static const double space16 = 64;

  static const EdgeInsets bottomSheetPadding = EdgeInsets.symmetric(
    horizontal: space4,
    vertical: space4,
  );

  static Widget verticalSpace(double height) => SizedBox(height: height);
  static Widget horizontalSpace(double width) => SizedBox(width: width);

  static Widget get verticalSpaceSm => verticalSpace(space2);
  static Widget get verticalSpaceMd => verticalSpace(space4);
  static Widget get verticalSpaceLg => verticalSpace(space6);
  static Widget get horizontalSpaceSm => horizontalSpace(space2);
  static Widget get horizontalSpaceMd => horizontalSpace(space4);
}

/// Insets from a spacing value.
extension DkInsets on num {
  EdgeInsets get allInsets => EdgeInsets.all(toDouble());
  EdgeInsets get horizontalInsets =>
      EdgeInsets.symmetric(horizontal: toDouble());
  EdgeInsets get verticalInsets => EdgeInsets.symmetric(vertical: toDouble());
}

/// The kit's colors (it is always dark).
abstract final class DkColors {
  static const Color white = Color(0xFFFFFFFF);
  static const Color gray100 = Color(0xFFF3F4F6);
  static const Color gray300 = Color(0xFFD1D5DB);
  static const Color gray400 = Color(0xFF9CA3AF);
  static const Color black = Color(0xFF000000);
  static const Color gray500 = Color(0xFF6B7280);
  static const Color gray600 = Color(0xFF4B5563);
  static const Color gray800 = Color(0xFF1F2937);
  static const Color gray900 = Color(0xFF111827);
  static const Color gray950 = Color(0xFF030712);
  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);
  static const Color accent = Color(0xFFFFD400);

  // Tool colors: one hue per kind of tool on the debug home, light enough
  // to read on the dark tiles. Some are used only by apps' own tools
  // (`DebugModule.accentColor`), so all are kept.
  static const Color toolBlue = Color(0xFF60A5FA);
  static const Color toolSky = Color(0xFF38BDF8);
  static const Color toolCyan = Color(0xFF22D3EE);
  static const Color toolTeal = Color(0xFF2DD4BF);
  static const Color toolGreen = Color(0xFF4ADE80);
  static const Color toolLime = Color(0xFFA3E635);
  static const Color toolAmber = Color(0xFFFBBF24);
  static const Color toolOrange = Color(0xFFFB923C);
  static const Color toolRed = Color(0xFFF87171);
  static const Color toolRose = Color(0xFFFB7185);
  static const Color toolPink = Color(0xFFF472B6);
  static const Color toolPurple = Color(0xFFC084FC);
  static const Color toolViolet = Color(0xFFA78BFA);
  static const Color toolIndigo = Color(0xFF818CF8);
  static const Color toolSlate = Color(0xFF94A3B8);
  static const Color toolEmerald = Color(0xFF34D399);
  static const Color toolYellow = Color(0xFFFDE047);
  static const Color toolFuchsia = Color(0xFFE879F9);
  static const Color toolStone = Color(0xFFA8A29E);
  static const Color toolBlush = Color(0xFFFECACA);
  static const Color toolMint = Color(0xFFBBF7D0);
  static const Color toolPeach = Color(0xFFFED7AA);

  /// Dark or white text, whichever reads better on [background].
  static Color onColor(Color background) =>
      background.computeLuminance() > 0.45 ? gray900 : white;
}

abstract final class DkRadius {
  static const BorderRadius md = BorderRadius.all(Radius.circular(8));
  static const BorderRadius lg = BorderRadius.all(Radius.circular(12));
  static const BorderRadius full = BorderRadius.all(Radius.circular(999));
}

abstract final class DkBorderWidth {
  static const double thin = 0.5;
  static const double regular = 1;
}

abstract final class DkIconSize {
  static const double sm = 20;
  static const double lg = 32;
}

/// Draws a border around a widget.
extension DkBorder on Widget {
  Widget withBorder({
    required Color color,
    double width = DkBorderWidth.regular,
    BorderRadius radius = BorderRadius.zero,
  }) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      borderRadius: radius,
      border: Border.all(color: color, width: width),
    ),
    child: this,
  );
}

/// The theme every kit page is drawn in.
abstract final class DkTheme {
  static ThemeData panel() => ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: DkColors.accent,
      brightness: Brightness.dark,
    ),
    scaffoldBackgroundColor: DkColors.black,
    appBarTheme: const AppBarTheme(
      backgroundColor: DkColors.black,
      foregroundColor: DkColors.white,
    ),
  );
}

/// Text styles for rich text (`TextSpan`), where `DkText` cannot be used.
abstract final class DkTypography {
  static const TextStyle code = TextStyle(
    fontSize: 12,
    fontFamily: 'monospace',
    // iOS and macOS have no font named "monospace".
    fontFamilyFallback: ['Menlo', 'Courier New', 'Courier'],
  );
  static const TextStyle labelMdSemiBold = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );
}
