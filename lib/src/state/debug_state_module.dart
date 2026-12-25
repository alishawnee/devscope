import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/state/debug_state_inspector_screen.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The live state of the app (fed by the app's state management).
class DebugStateModule extends DebugModule {
  const DebugStateModule();

  @override
  Color get accentColor => DkColors.toolPurple;

  @override
  String get id => 'state';

  @override
  String get title => 'State';

  @override
  IconData get icon => Icons.account_tree_outlined;

  @override
  String? get statusLabel {
    final errorCount = DebugStateLog.instance.entries
        .where((entry) => entry.status == DebugStateStatus.error)
        .length;
    return errorCount == 0 ? null : '$errorCount';
  }

  @override
  Listenable? get statusListenable => DebugStateLog.instance;

  @override
  Widget build(BuildContext context) => const DebugStateInspectorScreen();
}
