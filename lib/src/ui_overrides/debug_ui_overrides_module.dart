import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Text scale, direction, theme, color vision, grid, bounds, slow animations.
class DebugUiOverridesModule extends DebugModule {
  const DebugUiOverridesModule();

  @override
  Color get accentColor => DkColors.toolViolet;

  @override
  String get id => 'ui-accessibility';

  @override
  String get title => 'UI and accessibility';

  @override
  IconData get icon => Icons.accessibility_new;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  String? get statusLabel => DebugUiOverrides.instance.isActive ? 'On' : null;

  @override
  Listenable? get statusListenable => DebugUiOverrides.instance;

  @override
  Widget build(BuildContext context) => const DebugUiOverridesScreen();
}
