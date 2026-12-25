import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/crashes/debug_crashes_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Uncaught errors with their stack and the steps before them, kept across
/// restarts. The tile shows how many came since the list was last opened.
class DebugCrashesModule extends DebugModule {
  const DebugCrashesModule();

  @override
  Color get accentColor => DkColors.toolRose;

  @override
  String get id => 'crashes';

  @override
  String get title => 'Crashes';

  @override
  IconData get icon => Icons.report_outlined;

  @override
  String? get statusLabel {
    final unseenCount = DebugCrashStore.instance.unseenCount;
    return unseenCount == 0 ? null : '$unseenCount new';
  }

  @override
  Listenable? get statusListenable => DebugCrashStore.instance;

  @override
  Widget build(BuildContext context) => const DebugCrashesScreen();
}
