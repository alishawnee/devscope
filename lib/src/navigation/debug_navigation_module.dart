import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/navigation/debug_navigation_screen.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The route stack and opening any in-app location.
class DebugNavigationModule extends DebugModule {
  const DebugNavigationModule();

  @override
  Color get accentColor => DkColors.toolSky;

  @override
  String get id => 'navigation';

  /// Shown only when the app gives a route stack or a way to open locations.
  @override
  bool get isAvailable {
    final config = DebugKitRuntime.config;
    return config.routeStack != null || config.openLocation != null;
  }

  @override
  String get title => 'Navigation';

  @override
  IconData get icon => Icons.alt_route;

  @override
  DebugModuleGroup get group => DebugModuleGroup.screens;

  @override
  Widget build(BuildContext context) => const DebugNavigationScreen();
}
