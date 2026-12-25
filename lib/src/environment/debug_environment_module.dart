import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/environment/debug_environment_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Switches the server the app talks to. Hidden in an app that gives the
/// kit no servers (`DevScopeConfig.environments`).
class DebugEnvironmentModule extends DebugModule {
  const DebugEnvironmentModule();

  @override
  Color get accentColor => DkColors.toolMint;

  @override
  String get id => 'environment';

  @override
  bool get isAvailable => DebugKitRuntime.config.environments.isNotEmpty;

  @override
  String get title => 'Environment';

  @override
  IconData get icon => Icons.dns_outlined;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  String? get statusLabel =>
      debugReadEnvironment(DebugKitRuntime.config)?.isSwitched ?? false
      ? 'Switched'
      : null;

  @override
  Widget build(BuildContext context) => const DebugEnvironmentScreen();
}
