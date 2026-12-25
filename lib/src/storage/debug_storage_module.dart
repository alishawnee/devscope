import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/storage/debug_storage_screen.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// What the app keeps on the device. Shown only when the app gave the kit
/// a storage (`DevScopeConfig.storages`).
class DebugStorageModule extends DebugModule {
  const DebugStorageModule();

  @override
  Color get accentColor => DkColors.toolYellow;

  @override
  String get id => 'storage';

  @override
  bool get isAvailable => DebugKitRuntime.config.storages.isNotEmpty;

  @override
  String get title => 'Storage';

  @override
  IconData get icon => Icons.storage_outlined;

  @override
  Widget build(BuildContext context) => const DebugStorageScreen();
}
