import 'package:devscope/src/device/debug_device_screen.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// System, screen, accessibility settings and permissions.
class DebugDeviceModule extends DebugModule {
  const DebugDeviceModule();

  @override
  Color get accentColor => DkColors.toolTeal;

  @override
  String get id => 'device';

  @override
  String get title => 'Device';

  @override
  IconData get icon => Icons.phone_android;

  @override
  Widget build(BuildContext context) => const DebugDeviceScreen();
}
