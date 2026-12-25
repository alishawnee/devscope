import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/fresh_start/debug_fresh_start.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/restart/debug_app_restart.dart';
import 'package:devscope/src/restart/debug_restart_prompt.dart';
import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_confirm_sheet.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Says what will be erased, asks, erases it, then starts the app again: in
/// place when the app can (`DebugAppRestartScope`), else by asking the
/// tester to close it and open it again.
class DebugFreshStartScreen extends StatefulWidget {
  const DebugFreshStartScreen({
    super.key,
    this.freshStart,
    this.restart,
    this.closeApp,
  });

  /// [DebugFreshStart.ofApp] when null.
  final DebugFreshStart? freshStart;

  /// [DebugAppRestart.instance] when null.
  final DebugAppRestart? restart;

  /// [DebugPlatform.closeApp] when null.
  final VoidCallback? closeApp;

  @override
  State<DebugFreshStartScreen> createState() => _DebugFreshStartScreenState();
}

class _DebugFreshStartScreenState extends State<DebugFreshStartScreen>
    with DebugDarkModeWhileOpen {
  late final DebugFreshStart freshStart =
      widget.freshStart ?? DebugFreshStart.ofApp();
  DebugAppRestart get restart => widget.restart ?? DebugAppRestart.instance;
  VoidCallback? get closeApp => widget.closeApp ?? DebugPlatform.closeApp;

  bool isErasing = false;

  /// What could not be erased; null until the first try ends.
  List<String>? failedNames;

  Future<void> confirmAndErase() async {
    final isConfirmed = await DkBottomSheet.show<bool>(
      context: context,
      isScrollControlled: true,
      child: const DebugConfirmSheet(
        title: "Erase the app's data?",
        message:
            'The app starts as if just installed: signed out, with no '
            'settings. This cannot be undone.',
        confirmLabel: 'Erase',
      ),
    );
    if (isConfirmed != true || !mounted) return;
    setState(() => isErasing = true);
    final restart = this.restart;
    // Before erasing: the panel's dark theme must not stay where the app's
    // theme is not erased, nor the old one be saved again where it is.
    DebugDarkModeLock.restoreNow();
    final failed = await freshStart.run();
    if (mounted) {
      setState(() {
        isErasing = false;
        failedNames = failed;
      });
    }
    // Also when the panel was closed meanwhile (a QA build locking itself):
    // the running app still holds the old data.
    if (failed.isEmpty && restart.isHandled) restart.restart();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !isErasing,
    child: DkPanelPage(
      title: const DkText('Start fresh', style: DkTextStyle.titleLg),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          const DkText(
            "Erases the app's data on this device, to test it as if just "
            'installed. Nothing on the server changes.',
            style: DkTextStyle.caption,
          ),
          if (DebugKitRuntime.config.environments.isNotEmpty) ...[
            DkSpacing.verticalSpaceSm,
            const DkText(
              'The server chosen in Environment may be erased too: check it '
              'after the app starts.',
              color: DkTextColor.warning,
              style: DkTextStyle.caption,
            ),
          ],
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Erased',
            icon: Icons.delete_outline,
            iconColor: DkColors.error,
            child: _NameList([
              for (final storage in freshStart.erasedStorages) storage.name,
              if (freshStart.clearAppData != null)
                DebugFreshStart.appCleanupLabel,
              'Image caches',
            ]),
          ),
          if (freshStart.keptStorages.isNotEmpty) ...[
            DkSpacing.verticalSpaceMd,
            DebugSectionCard(
              title: 'Kept: read-only',
              icon: Icons.lock_outline,
              iconColor: DkColors.warning,
              child: _NameList([
                for (final storage in freshStart.keptStorages) storage.name,
              ]),
            ),
          ],
          DkSpacing.verticalSpaceMd,
          ..._result(),
          if (failedNames?.isNotEmpty ?? true)
            DkButton.danger(
              text: failedNames == null ? 'Erase and start fresh' : 'Try again',
              icon: Icons.cleaning_services_outlined,
              isFullWidth: true,
              isLoading: isErasing,
              onPressed: freshStart.isPossible && !isErasing
                  ? confirmAndErase
                  : null,
            ),
        ],
      ),
    ),
  );

  List<Widget> _result() {
    final failedNames = this.failedNames;
    if (failedNames == null || isErasing) return const [];
    return [
      if (failedNames.isNotEmpty) ...[
        DebugSectionCard(
          title: 'Not erased (the Logs say why)',
          icon: Icons.error_outline,
          iconColor: DkColors.error,
          child: _NameList(failedNames),
        ),
        DkSpacing.verticalSpaceMd,
      ],
      DebugRestartPrompt(
        restart: restart,
        closeApp: closeApp,
        reason: 'it still holds the old data in memory',
      ),
      DkSpacing.verticalSpaceMd,
    ];
  }
}

class _NameList extends StatelessWidget {
  const _NameList(this.names);

  final List<String> names;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final name in names) DkText(name, style: DkTextStyle.bodyMedium),
    ],
  );
}
