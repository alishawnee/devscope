import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/deep_links/debug_deep_links_screen.dart';
import 'package:devscope/src/deep_links/debug_notification_log.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Opens any deep link in the app, sends it test notifications, and shows
/// the ones it received.
class DebugDeepLinksModule extends DebugModule {
  const DebugDeepLinksModule();

  @override
  Color get accentColor => DkColors.toolFuchsia;

  @override
  String get id => DebugBuiltInModuleIds.deepLinks;

  /// Shown only when the app gives a way to open a link or to handle a test
  /// notification.
  @override
  bool get isAvailable =>
      DebugKitRuntime.config.openDeepLink != null ||
      DebugKitRuntime.config.onTestNotification != null;

  @override
  String get title => 'Deep links';

  @override
  IconData get icon => Icons.link;

  @override
  DebugModuleGroup get group => DebugModuleGroup.screens;

  @override
  String? get statusLabel {
    final count = DebugNotificationLog.instance.length;
    return count == 0 ? null : '$count';
  }

  @override
  Listenable? get statusListenable => DebugNotificationLog.instance;

  @override
  Widget build(BuildContext context) => const DebugDeepLinksScreen();
}
