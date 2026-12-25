import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A titled section of square tiles on the debug home: three per row on a
/// phone, more on a wider screen.
class DebugToolGridSection extends StatelessWidget {
  const DebugToolGridSection({
    super.key,
    required this.title,
    required this.tiles,
  });

  final String title;
  final List<Widget> tiles;

  /// The smallest width a tile is given before another column is added.
  static const double minimumTileWidth = 110;
  static const int minimumColumnCount = 3;

  @override
  Widget build(BuildContext context) {
    if (tiles.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DkText(
          title.toUpperCase(),
          color: DkTextColor.tertiary,
          style: DkTextStyle.label,
        ),
        DkSpacing.verticalSpaceSm,
        LayoutBuilder(
          builder: (context, constraints) {
            final columnCount = (constraints.maxWidth / minimumTileWidth)
                .floor()
                .clamp(minimumColumnCount, 8);
            return GridView.count(
              crossAxisCount: columnCount,
              mainAxisSpacing: DkSpacing.space2,
              crossAxisSpacing: DkSpacing.space2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: tiles,
            );
          },
        ),
      ],
    );
  }
}

/// The color of a group's tiles that set none of their own.
extension DebugModuleGroupLook on DebugModuleGroup {
  Color get accentColor => switch (this) {
    DebugModuleGroup.inspect => DkColors.toolBlue,
    DebugModuleGroup.simulate => DkColors.toolAmber,
    DebugModuleGroup.screens => DkColors.toolTeal,
  };
}
