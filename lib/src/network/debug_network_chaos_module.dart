import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/screens/debug_network_chaos_screen.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Delays, failures and mock answers injected into requests.
class DebugNetworkChaosModule extends DebugModule {
  const DebugNetworkChaosModule();

  @override
  Color get accentColor => DkColors.toolAmber;

  @override
  String get id => 'network-chaos';

  @override
  String get title => 'Network chaos';

  @override
  IconData get icon => Icons.bolt;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  String? get statusLabel =>
      DebugNetworkChaos.instance.settings.isActive ? 'On' : null;

  @override
  Listenable? get statusListenable => DebugNetworkChaos.instance;

  @override
  Widget build(BuildContext context) => const DebugNetworkChaosScreen();
}
