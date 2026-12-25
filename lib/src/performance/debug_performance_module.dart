import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/performance/debug_performance_screen.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Startup, frame times, slow frames, memory and the image cache; the weak
/// device, which is the status on its tile.
class DebugPerformanceModule extends DebugModule {
  const DebugPerformanceModule();

  @override
  Color get accentColor => DkColors.toolLime;

  @override
  String get id => 'performance';

  @override
  String get title => 'Performance';

  @override
  IconData get icon => Icons.speed;

  @override
  String? get statusLabel => DebugWeakDevice.instance.isActive ? 'On' : null;

  @override
  Listenable get statusListenable => DebugWeakDevice.instance;

  @override
  Widget build(BuildContext context) => const DebugPerformanceScreen();
}
