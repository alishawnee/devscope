import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/logs/debug_logs_screen.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Every log line, masked, in Talker's screen.
class DebugLogsModule extends DebugModule {
  const DebugLogsModule();

  @override
  Color get accentColor => DkColors.toolSlate;

  @override
  String get id => 'logs';

  @override
  String get title => 'Logs';

  @override
  IconData get icon => Icons.receipt_long_outlined;

  @override
  String? get statusLabel => '${DebugKitRuntime.talker.history.length}';

  @override
  Widget build(BuildContext context) => const DebugLogsScreen();
}
