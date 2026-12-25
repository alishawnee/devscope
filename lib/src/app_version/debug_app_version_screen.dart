import 'package:devscope/src/app_version/debug_app_version.dart';
import 'package:devscope/src/restart/debug_app_restart.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Makes the app take itself for an older or a newer version
/// ([DebugAppVersion]), then starts it again when it can, so that it checks
/// for an update.
class DebugAppVersionScreen extends StatefulWidget {
  const DebugAppVersionScreen({super.key, this.appVersion, this.restart});

  /// [DebugAppVersion.instance] when null.
  final DebugAppVersion? appVersion;

  /// [DebugAppRestart.instance] when null.
  final DebugAppRestart? restart;

  @override
  State<DebugAppVersionScreen> createState() => _DebugAppVersionScreenState();
}

class _DebugAppVersionScreenState extends State<DebugAppVersionScreen>
    with DebugDarkModeWhileOpen {
  final TextEditingController versionController = TextEditingController();
  String? versionError;

  DebugAppVersion get appVersion =>
      widget.appVersion ?? DebugAppVersion.instance;
  DebugAppRestart get restart => widget.restart ?? DebugAppRestart.instance;

  @override
  void dispose() {
    versionController.dispose();
    super.dispose();
  }

  void useTypedVersion() {
    final version = versionController.text.trim();
    final isValid = debugIsVersion(version);
    setState(
      () => versionError = isValid ? null : 'Enter a version, such as 1.0.0',
    );
    if (isValid) appVersion.pretend(version);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appVersion,
      builder: (context, _) {
        final installed = appVersion.installed;
        final pretended = appVersion.pretended;
        final choices = installed == null
            ? const <String, String>{}
            : debugVersionChoices(installed);
        return DkPanelPage(
          title: const DkText('App version', style: DkTextStyle.titleLg),
          actions: [
            DkIconButton.sm(
              icon: Icons.restart_alt,
              tooltip: 'Back to the installed version',
              iconColor: DkColors.white,
              onPressed: pretended == null ? null : appVersion.reset,
            ),
          ],
          body: ListView(
            padding: DkSpacing.space4.allInsets,
            children: [
              DebugSectionCard(
                title: 'The app takes itself for',
                icon: Icons.system_update,
                iconColor: DkColors.info,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DkText(
                      pretended ?? installed ?? 'Not known yet',
                      style: DkTextStyle.titleLg,
                    ),
                    DkText(
                      installed == null
                          ? 'The app has not read its version with '
                                'DebugAppVersion.of() yet'
                          : pretended == null
                          ? 'the installed version'
                          : 'installed: $installed',
                      color: installed == null || pretended != null
                          ? DkTextColor.warning
                          : DkTextColor.tertiary,
                      style: DkTextStyle.caption,
                    ),
                  ],
                ),
              ),
              DkSpacing.verticalSpaceMd,
              DebugSectionCard(
                title: 'Another version',
                icon: Icons.history,
                iconColor: DkColors.warning,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (choices.isNotEmpty) ...[
                      DebugChoiceChips<String?>(
                        choices: choices.values.toList(),
                        selectedChoice: pretended,
                        labelOf: (version) => [
                          for (final choice in choices.entries)
                            if (choice.value == version)
                              '${choice.key} (${choice.value})',
                        ].join(),
                        onSelected: (version) => appVersion.pretend(version!),
                      ),
                      DkSpacing.verticalSpaceMd,
                    ],
                    DkTextField(
                      controller: versionController,
                      label: 'Version',
                      placeholder: '1.0.0',
                      errorText: versionError,
                    ),
                    DkSpacing.verticalSpaceMd,
                    DkButton.secondary(
                      text: 'Use this version',
                      isFullWidth: true,
                      onPressed: useTypedVersion,
                    ),
                  ],
                ),
              ),
              if (restart.isHandled) ...[
                DkSpacing.verticalSpaceMd,
                DkButton.primary(
                  text: 'Restart the app',
                  isFullWidth: true,
                  onPressed: restart.restart,
                ),
              ],
              DkSpacing.verticalSpaceMd,
              if (!restart.isHandled) ...[
                const DkText(
                  'This app cannot start again from the panel, so the version '
                  'counts from its next check for an update. If it checks only '
                  'when it opens, wrap it in a DebugAppRestartScope: closing '
                  'it goes back to the installed version.',
                  color: DkTextColor.warning,
                  style: DkTextStyle.caption,
                ),
                DkSpacing.verticalSpaceMd,
              ],
              const DkText(
                'Closing the app goes back to the installed version. The '
                'panel itself always shows the installed one.',
                color: DkTextColor.tertiary,
                style: DkTextStyle.caption,
              ),
            ],
          ),
        );
      },
    );
  }
}
