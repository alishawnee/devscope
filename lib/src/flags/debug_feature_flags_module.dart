import 'package:devscope/src/flags/debug_feature_flags.dart';
import 'package:devscope/src/flags/debug_feature_flags_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The app's feature flags, overridden for this run. Shown only when the
/// app registers flags (`DevScopeConfig.featureFlags`, which
/// `DevScope.configure` registers).
class DebugFeatureFlagsModule extends DebugModule {
  const DebugFeatureFlagsModule();

  @override
  Color get accentColor => DkColors.toolPink;

  @override
  String get id => 'feature-flags';

  @override
  bool get isAvailable => DebugFeatureFlags.instance.flags.isNotEmpty;

  @override
  String get title => 'Feature flags';

  @override
  IconData get icon => Icons.flag_outlined;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  String? get statusLabel {
    final overrideCount = DebugFeatureFlags.instance.overrideRows().length;
    return overrideCount == 0 ? null : '$overrideCount';
  }

  @override
  Listenable? get statusListenable => DebugFeatureFlags.instance;

  @override
  Widget build(BuildContext context) => const DebugFeatureFlagsScreen();
}
