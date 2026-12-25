import 'package:devscope/src/flags/debug_feature_flags.dart';
import 'package:devscope/src/flags/widgets/debug_feature_flag_tile.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The app's feature flags: each one's value and where it comes from
/// (override, remote or default), a switch to override it for this run,
/// and a reset for all overrides.
class DebugFeatureFlagsScreen extends StatefulWidget {
  const DebugFeatureFlagsScreen({super.key, this.featureFlags});

  /// [DebugFeatureFlags.instance] when null.
  final DebugFeatureFlags? featureFlags;

  @override
  State<DebugFeatureFlagsScreen> createState() =>
      _DebugFeatureFlagsScreenState();
}

class _DebugFeatureFlagsScreenState extends State<DebugFeatureFlagsScreen>
    with DebugDarkModeWhileOpen {
  DebugFeatureFlags get featureFlags =>
      widget.featureFlags ?? DebugFeatureFlags.instance;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: featureFlags,
      builder: (context, _) => DkPanelPage(
        title: const DkText('Feature flags', style: DkTextStyle.titleLg),
        actions: [
          DkIconButton.sm(
            icon: Icons.restart_alt,
            tooltip: 'Clear every override',
            iconColor: DkColors.white,
            onPressed: featureFlags.hasOverrides
                ? featureFlags.clearOverrides
                : null,
          ),
        ],
        body: ListView(
          padding: DkSpacing.space4.allInsets,
          children: [
            const DkText(
              'Overrides last until the app is closed.',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
            DkSpacing.verticalSpaceSm,
            for (final flag in featureFlags.flags)
              DebugFeatureFlagTile(flag: flag, featureFlags: featureFlags),
          ],
        ),
      ),
    );
  }
}
