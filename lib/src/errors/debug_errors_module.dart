import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/errors/debug_error_entry.dart';
import 'package:devscope/src/errors/debug_errors_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Uncaught and logged errors with stack traces.
class DebugErrorsModule extends DebugModule {
  const DebugErrorsModule();

  @override
  Color get accentColor => DkColors.toolRed;

  @override
  String get id => 'errors';

  @override
  String get title => 'Errors';

  @override
  IconData get icon => Icons.error_outline;

  @override
  String? get statusLabel {
    final errorCount = DebugErrorEntry.countIn(DebugKitRuntime.talker.history);
    return errorCount == 0 ? null : '$errorCount';
  }

  @override
  Widget build(BuildContext context) => const DebugErrorsScreen();
}
