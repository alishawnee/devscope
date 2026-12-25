import 'package:devscope/src/app_info/debug_app_info_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Version, build, environment, commit and build date.
class DebugAppInfoModule extends DebugModule {
  const DebugAppInfoModule();

  @override
  Color get accentColor => DkColors.toolCyan;

  @override
  String get id => 'app-info';

  @override
  String get title => 'App info';

  @override
  IconData get icon => Icons.info_outline;

  @override
  Widget build(BuildContext context) => const DebugAppInfoScreen();
}
