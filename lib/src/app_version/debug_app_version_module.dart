import 'package:devscope/src/app_version/debug_app_version.dart';
import 'package:devscope/src/app_version/debug_app_version_screen.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The version the app takes itself for, to see its update screens. Hidden
/// in an app that does not read it (`DevScopeConfig.usesDebugAppVersion`).
class DebugAppVersionModule extends DebugModule {
  const DebugAppVersionModule();

  @override
  Color get accentColor => DkColors.toolPeach;

  @override
  String get id => DebugBuiltInModuleIds.appVersion;

  @override
  bool get isAvailable => DebugKitRuntime.config.usesDebugAppVersion;

  @override
  String get title => 'App version';

  @override
  IconData get icon => Icons.system_update;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  String? get statusLabel =>
      DebugAppVersion.instance.pretended == null ? null : 'Changed';

  @override
  Listenable? get statusListenable => DebugAppVersion.instance;

  @override
  Widget build(BuildContext context) => const DebugAppVersionScreen();
}
