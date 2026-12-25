import 'package:devscope/src/fresh_start/debug_fresh_start.dart';
import 'package:devscope/src/fresh_start/debug_fresh_start_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Erases the app's data and starts it again, as if just installed. Hidden
/// in an app that gave the kit no way to erase anything
/// (`DevScopeConfig.clearAppData`, or a storage that can delete).
class DebugFreshStartModule extends DebugModule {
  const DebugFreshStartModule();

  @override
  Color get accentColor => DkColors.toolBlush;

  @override
  String get id => 'start-fresh';

  @override
  bool get isAvailable => DebugFreshStart.ofApp().isPossible;

  @override
  String get title => 'Start fresh';

  @override
  IconData get icon => Icons.cleaning_services_outlined;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  Widget build(BuildContext context) => const DebugFreshStartScreen();
}
