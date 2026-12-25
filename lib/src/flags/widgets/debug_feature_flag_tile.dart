import 'package:devscope/src/flags/debug_feature_flags.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// One flag: its title, description and source, a switch that overrides
/// it, and a button that drops the override.
class DebugFeatureFlagTile extends StatelessWidget {
  const DebugFeatureFlagTile({
    super.key,
    required this.flag,
    required this.featureFlags,
  });

  final DebugFeatureFlag flag;
  final DebugFeatureFlags featureFlags;

  @override
  Widget build(BuildContext context) {
    final (value: isEnabled, :source) = featureFlags.resolve(flag.key);
    final isOverridden = source == DebugFeatureFlagSource.override;
    return Padding(
      padding: DkSpacing.space2.verticalInsets,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DkText(flag.title, style: DkTextStyle.bodyMedium),
                if (flag.description case final description?)
                  DkText(
                    description,
                    color: DkTextColor.tertiary,
                    style: DkTextStyle.caption,
                  ),
                DkText(
                  '${flag.key} · ${source.label}',
                  color: isOverridden
                      ? DkTextColor.warning
                      : DkTextColor.tertiary,
                  style: DkTextStyle.caption,
                ),
              ],
            ),
          ),
          if (isOverridden)
            DkIconButton.sm(
              icon: Icons.undo,
              tooltip: 'Drop the override of ${flag.title}',
              iconColor: DkColors.white,
              onPressed: () => featureFlags.clearOverride(flag.key),
            ),
          Switch(
            value: isEnabled,
            onChanged: (value) => featureFlags.setOverride(flag.key, value),
          ),
        ],
      ),
    );
  }
}
