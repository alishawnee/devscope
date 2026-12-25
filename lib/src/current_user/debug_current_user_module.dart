import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/current_user/debug_current_user_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Who is signed in to the app.
class DebugCurrentUserModule extends DebugModule {
  const DebugCurrentUserModule();

  @override
  Color get accentColor => DkColors.toolStone;

  @override
  String get id => 'current-user';

  /// Shown only when the app says who its user is.
  @override
  bool get isAvailable => DebugKitRuntime.config.currentUser != null;

  @override
  String get title => 'Current user';

  @override
  IconData get icon => Icons.person_outline;

  @override
  Widget build(BuildContext context) => const DebugCurrentUserScreen();
}
