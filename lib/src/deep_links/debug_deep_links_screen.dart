import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/deep_links/debug_deep_link.dart';
import 'package:devscope/src/deep_links/debug_deep_link_log.dart';
import 'package:devscope/src/deep_links/debug_notification_details_screen.dart';
import 'package:devscope/src/deep_links/debug_notification_log.dart';
import 'package:devscope/src/deep_links/debug_test_notification_screen.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Closes the panel, so the tester sees where [link] leads, then hands it
/// to the app.
void openDebugDeepLink(BuildContext context, Uri link) {
  if (DebugPanelState.isOpen.value) {
    DebugPanelState.closeOn(Navigator.of(context));
  }
  unawaited(DebugDeepLinkLog.instance.open(link));
}

/// Opens a typed or saved link in the app, and lists the links opened
/// before (with where each landed) and the notifications received, real ones
/// and test ones sent from here.
class DebugDeepLinksScreen extends StatefulWidget {
  const DebugDeepLinksScreen({super.key});

  @override
  State<DebugDeepLinksScreen> createState() => _DebugDeepLinksScreenState();
}

class _DebugDeepLinksScreenState extends State<DebugDeepLinksScreen>
    with DebugDarkModeWhileOpen {
  final TextEditingController linkController = TextEditingController();
  final Map<String, String> savedLinks = DebugKitRuntime.config.deepLinks;
  String? linkError;
  String? selectedName;

  @override
  void dispose() {
    linkController.dispose();
    super.dispose();
  }

  void openTypedLink() {
    final link = parseDebugDeepLink(linkController.text);
    setState(
      () => linkError = link == null
          ? 'Enter a link, such as myapp://orders/5'
          : null,
    );
    if (link != null) openDebugDeepLink(context, link);
  }

  void selectSavedLink(String name) => setState(() {
    selectedName = name;
    linkError = null;
    linkController.text = savedLinks[name] ?? '';
  });

  void openNotification(DebugNotification notification) => unawaited(
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) =>
            DebugNotificationDetailsScreen(notification: notification),
      ),
    ),
  );

  void openTestNotification() => unawaited(
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) => const DebugTestNotificationScreen(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText('Deep links', style: DkTextStyle.titleLg),
      body: ListenableBuilder(
        listenable: Listenable.merge([
          DebugDeepLinkLog.instance,
          DebugNotificationLog.instance,
        ]),
        builder: (context, _) => ListView(
          padding: DkSpacing.space4.allInsets,
          children: [
            if (DebugKitRuntime.config.openDeepLink != null) ...[
              _openCard(),
              DkSpacing.verticalSpaceMd,
            ],
            _notificationsCard(),
            DkSpacing.verticalSpaceMd,
            _openedCard(),
          ],
        ),
      ),
    );
  }

  Widget _openCard() => DebugSectionCard(
    title: 'Open a link',
    icon: Icons.open_in_new,
    iconColor: DkColors.warning,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (savedLinks.isNotEmpty) ...[
          DebugChoiceChips<String?>(
            choices: savedLinks.keys.toList(),
            selectedChoice: selectedName,
            labelOf: (name) => name ?? '',
            onSelected: (name) => selectSavedLink(name ?? ''),
          ),
          DkSpacing.verticalSpaceMd,
        ],
        DkTextField(
          controller: linkController,
          label: 'Link',
          placeholder: 'myapp://orders/5',
          keyboardType: TextInputType.url,
          errorText: linkError,
        ),
        DkSpacing.verticalSpaceMd,
        DkButton.primary(
          text: 'Open',
          isFullWidth: true,
          onPressed: openTypedLink,
        ),
      ],
    ),
  );

  Widget _notificationsCard() {
    final notifications = DebugNotificationLog.instance.newestFirst;
    return DebugSectionCard(
      title: 'Notifications received',
      icon: Icons.notifications_outlined,
      iconColor: DkColors.info,
      trailing: notifications.isEmpty
          ? const SizedBox.shrink()
          : DkIconButton.sm(
              icon: Icons.delete_outline,
              tooltip: 'Clear the notifications',
              iconColor: DkColors.white,
              onPressed: DebugNotificationLog.instance.clear,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (notifications.isEmpty)
            const DkText(
              'None yet. The app hands them over with '
              'DebugNotificationLog (see the docs).',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          for (final notification in notifications)
            _DebugLinkTile(
              title: notification.title ?? '(no title)',
              subtitle: [
                debugClockTime(notification.at),
                if (notification.isTest) 'test',
                if (notification.wasTapped) 'tapped',
                if (notification.error case final error?)
                  'Failed: $error'
                else
                  ?notification.body,
              ].join(' · '),
              hasFailed: notification.error != null,
              onTap: () => openNotification(notification),
              trailing: const Icon(
                Icons.chevron_right,
                size: DkIconSize.sm,
                color: DkColors.gray500,
              ),
            ),
          if (DebugKitRuntime.config.onTestNotification != null) ...[
            DkSpacing.verticalSpaceMd,
            DkButton.primary(
              text: 'Send a test notification',
              isFullWidth: true,
              onPressed: openTestNotification,
            ),
          ],
        ],
      ),
    );
  }

  Widget _openedCard() {
    final openedLinks = DebugDeepLinkLog.instance.newestFirst;
    if (openedLinks.isEmpty) return const SizedBox.shrink();
    return DebugSectionCard(
      title: 'Opened from here',
      icon: Icons.history,
      iconColor: DkColors.accent,
      child: Column(
        children: [
          for (final opened in openedLinks)
            _DebugLinkTile(
              title: opened.shownLink,
              subtitle: '${debugClockTime(opened.at)} · ${opened.outcome}',
              hasFailed: opened.error != null,
              trailing: DkIconButton.sm(
                icon: Icons.replay,
                tooltip: 'Open it again',
                iconColor: DkColors.white,
                onPressed: () => openDebugDeepLink(context, opened.link),
              ),
            ),
        ],
      ),
    );
  }
}

/// `12:04:05`.
String debugClockTime(DateTime at) =>
    at.toLocal().toIso8601String().substring(11, 19);

class _DebugLinkTile extends StatelessWidget {
  const _DebugLinkTile({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
    this.hasFailed = false,
  });

  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;
  final bool hasFailed;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: DkSpacing.space2.verticalInsets,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DkText(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.bodyMedium,
                  ),
                  DkText(
                    subtitle,
                    color: hasFailed ? DkTextColor.error : DkTextColor.tertiary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
            DkSpacing.horizontalSpaceSm,
            trailing,
          ],
        ),
      ),
    );
  }
}
