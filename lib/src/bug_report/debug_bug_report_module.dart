import 'package:devscope/src/bug_report/debug_bug_report_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A one-tap bug report of the screen the panel was opened from: the
/// screenshot marked up, a description, device and app, the route, and the
/// last log lines and calls, masked, through the share sheet.
class DebugBugReportModule extends DebugModule {
  const DebugBugReportModule();

  @override
  Color get accentColor => DkColors.toolOrange;

  @override
  String get id => 'bug-report';

  @override
  String get title => 'Report a bug';

  @override
  IconData get icon => Icons.feedback_outlined;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  Widget build(BuildContext context) => const DebugBugReportScreen();
}
