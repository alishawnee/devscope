import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/screens/debug_network_inspector_screen.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Every HTTP call of the app, masked: search, filter, cURL, resend, HAR.
class DebugNetworkInspectorModule extends DebugModule {
  const DebugNetworkInspectorModule();

  @override
  Color get accentColor => DkColors.toolBlue;

  @override
  String get id => 'network-inspector';

  @override
  String get title => 'Network inspector';

  @override
  IconData get icon => Icons.swap_vert_circle_outlined;

  @override
  String? get statusLabel => '${DebugNetworkLog.instance.calls.length}';

  @override
  Listenable? get statusListenable => DebugNetworkLog.instance;

  @override
  Widget build(BuildContext context) => const DebugNetworkInspectorScreen();
}
