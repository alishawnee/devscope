import 'dart:convert';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/deep_links/debug_deep_link.dart';
import 'package:devscope/src/deep_links/debug_deep_links_screen.dart';
import 'package:devscope/src/deep_links/debug_notification_log.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_json_tree.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One received notification: its texts, its payload (masked) and its link,
/// which can be opened without sending the notification again.
class DebugNotificationDetailsScreen extends StatefulWidget {
  const DebugNotificationDetailsScreen({super.key, required this.notification});

  final DebugNotification notification;

  @override
  State<DebugNotificationDetailsScreen> createState() =>
      _DebugNotificationDetailsScreenState();
}

class _DebugNotificationDetailsScreenState
    extends State<DebugNotificationDetailsScreen>
    with DebugDarkModeWhileOpen {
  DebugNotification get notification => widget.notification;

  String? get shownLink => switch (notification.link) {
    final link? => maskedDebugDeepLink(link),
    null => null,
  };

  Future<void> copyPayload() async {
    final payload = const JsonEncoder.withIndent('  ').convert({
      'receivedAt': notification.at.toIso8601String(),
      'wasTapped': notification.wasTapped,
      if (notification.isTest) 'isTest': true,
      'error': ?notification.error,
      'title': ?notification.title,
      'body': ?notification.body,
      'link': ?shownLink,
      'data': notification.data,
    });
    await Clipboard.setData(ClipboardData(text: payload));
    if (!mounted) return;
    DkToast.showSuccess(context, 'Notification copied (masked)');
  }

  @override
  Widget build(BuildContext context) {
    final link = notification.link;
    return DkPanelPage(
      title: const DkText('Notification', style: DkTextStyle.titleLg),
      actions: [
        DkIconButton.sm(
          icon: Icons.copy,
          tooltip: 'Copy the notification',
          iconColor: DkColors.white,
          onPressed: copyPayload,
        ),
      ],
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugSectionCard(
            title: 'Notification',
            icon: Icons.notifications_outlined,
            iconColor: DkColors.info,
            child: DebugKeyValueBlock(
              entries: {
                'Received': '${notification.at.toLocal()}',
                'Tapped': notification.wasTapped ? 'yes' : 'no',
                if (notification.isTest) 'Test': 'sent from the panel',
                'Failed': ?notification.error,
                'Title': notification.title ?? '(none)',
                'Body': notification.body ?? '(none)',
                'Link': shownLink ?? '(none)',
              },
            ),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Data',
            icon: Icons.data_object,
            iconColor: DkColors.accent,
            child: DebugJsonTree(data: notification.data),
          ),
          if (link != null && DebugKitRuntime.config.openDeepLink != null) ...[
            DkSpacing.verticalSpaceLg,
            DkButton.primary(
              text: 'Open its link',
              isFullWidth: true,
              onPressed: () => openDebugDeepLink(context, link),
            ),
          ],
        ],
      ),
    );
  }
}
