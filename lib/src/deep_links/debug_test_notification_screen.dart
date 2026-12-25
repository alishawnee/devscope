import 'dart:async';
import 'dart:convert';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/deep_links/debug_notification_log.dart';
import 'package:devscope/src/deep_links/debug_test_notification.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Writes a push notification, or takes one of the app's own
/// (`DevScopeConfig.testNotifications`), and hands it to the app as if it
/// had been received or tapped. The panel closes first, so the tester sees
/// what the app does with it; opened again, the page has the last one sent.
class DebugTestNotificationScreen extends StatefulWidget {
  const DebugTestNotificationScreen({super.key});

  @override
  State<DebugTestNotificationScreen> createState() =>
      _DebugTestNotificationScreenState();
}

class _DebugTestNotificationScreenState
    extends State<DebugTestNotificationScreen>
    with DebugDarkModeWhileOpen {
  final TextEditingController titleController = TextEditingController();
  final TextEditingController bodyController = TextEditingController();
  final TextEditingController dataController = TextEditingController();
  final Map<String, DebugTestNotification> savedNotifications =
      DebugKitRuntime.config.testNotifications;
  bool isTapped = false;
  String? selectedName;
  String? titleError;
  String? dataError;

  @override
  void initState() {
    super.initState();
    if (DebugNotificationLog.instance.lastTest case final last?) fill(last);
  }

  @override
  void dispose() {
    titleController.dispose();
    bodyController.dispose();
    dataController.dispose();
    super.dispose();
  }

  void selectSaved(String name) {
    final saved = savedNotifications[name];
    if (saved == null) return;
    setState(() {
      selectedName = name;
      titleError = null;
      dataError = null;
      fill(saved);
    });
  }

  void fill(DebugTestNotification notification) {
    isTapped = notification.isTapped;
    titleController.text = notification.title ?? '';
    bodyController.text = notification.body ?? '';
    dataController.text = notification.data.isEmpty
        ? ''
        : const JsonEncoder.withIndent('  ').convert(notification.data);
  }

  void send() {
    final title = titleController.text.trim();
    final body = bodyController.text.trim();
    var data = const <String, String>{};
    String? dataProblem;
    try {
      data = parseDebugNotificationData(dataController.text);
    } on FormatException catch (problem) {
      dataProblem = problem.message;
    }
    final isEmpty =
        title.isEmpty && body.isEmpty && data.isEmpty && dataProblem == null;
    setState(() {
      dataError = dataProblem;
      titleError = isEmpty ? 'Enter a title, a body or data' : null;
    });
    if (isEmpty || dataProblem != null) return;
    if (DebugPanelState.isOpen.value) {
      DebugPanelState.closeOn(Navigator.of(context));
    }
    unawaited(
      DebugNotificationLog.instance.sendTest(
        DebugTestNotification(
          title: title.isEmpty ? null : title,
          body: body.isEmpty ? null : body,
          data: data,
          isTapped: isTapped,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText('Test notification', style: DkTextStyle.titleLg),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugSectionCard(
            title: 'Notification',
            icon: Icons.notifications_active_outlined,
            iconColor: DkColors.info,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (savedNotifications.isNotEmpty) ...[
                  DebugChoiceChips<String?>(
                    choices: savedNotifications.keys.toList(),
                    selectedChoice: selectedName,
                    labelOf: (name) => name ?? '',
                    onSelected: (name) => selectSaved(name ?? ''),
                  ),
                  DkSpacing.verticalSpaceMd,
                ],
                DkTextField(
                  controller: titleController,
                  label: 'Title',
                  isProse: true,
                  errorText: titleError,
                ),
                DkSpacing.verticalSpaceMd,
                DkTextField(
                  controller: bodyController,
                  label: 'Body',
                  isProse: true,
                  minLines: 1,
                  maxLines: 4,
                ),
                DkSpacing.verticalSpaceMd,
                DkTextField(
                  controller: dataController,
                  label: 'Data (JSON)',
                  placeholder: '{"link": "myapp://orders/5"}',
                  errorText: dataError,
                  minLines: 3,
                  maxLines: 10,
                ),
              ],
            ),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'How it arrives',
            icon: Icons.touch_app_outlined,
            iconColor: DkColors.accent,
            child: DebugChoiceChips<bool>(
              choices: const [false, true],
              selectedChoice: isTapped,
              labelOf: (isTapped) =>
                  isTapped ? 'Tapped' : 'While the app is open',
              onSelected: (isTapped) =>
                  setState(() => this.isTapped = isTapped),
            ),
          ),
          DkSpacing.verticalSpaceLg,
          DkButton.primary(text: 'Send', isFullWidth: true, onPressed: send),
        ],
      ),
    );
  }
}
