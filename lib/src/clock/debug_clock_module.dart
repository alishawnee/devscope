import 'package:devscope/src/clock/debug_clock.dart';
import 'package:devscope/src/clock/debug_clock_screen.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The app's time, moved forward or back. Hidden in an app that does not
/// read it (`DevScopeConfig.usesDebugClock`).
class DebugClockModule extends DebugModule {
  const DebugClockModule();

  @override
  Color get accentColor => DkColors.toolGreen;

  @override
  String get id => DebugBuiltInModuleIds.clock;

  @override
  bool get isAvailable => DebugKitRuntime.config.usesDebugClock;

  @override
  String get title => 'Clock';

  @override
  IconData get icon => Icons.schedule;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  String? get statusLabel => DebugClock.instance.isMoved ? 'Moved' : null;

  @override
  Listenable? get statusListenable => DebugClock.instance;

  @override
  Widget build(BuildContext context) => const DebugClockScreen();
}
