import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/mock/app/debug_mocks_screen.dart';
import 'package:devscope/src/mock/app/dev_mocks.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The app's mocks: on or off, the scenario, a forced response per
/// endpoint, the mock state and the requests mocked. Shown only when mocks
/// are configured (`DevScopeConfig.mocks`, or `DevMocks.instance`).
class DebugMocksModule extends DebugModule {
  const DebugMocksModule();

  @override
  String get id => 'mocks';

  @override
  String get title => 'Mocks';

  @override
  IconData get icon => Icons.dns_outlined;

  @override
  Color get accentColor => DkColors.toolEmerald;

  @override
  DebugModuleGroup get group => DebugModuleGroup.simulate;

  @override
  bool get isAvailable => DevMocks.instance.isConfigured;

  @override
  String? get statusLabel {
    final mocks = DevMocks.instance;
    if (!mocks.isEnabled) return null;
    return mocks.activeScenario?.name ?? 'On';
  }

  @override
  Listenable? get statusListenable => DevMocks.instance;

  @override
  Widget build(BuildContext context) => const DebugMocksScreen();
}
