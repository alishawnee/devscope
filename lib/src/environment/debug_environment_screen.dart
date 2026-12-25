import 'dart:async';

import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/environment/debug_production.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/qa/debug_qa_policy.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/restart/debug_app_restart.dart';
import 'package:devscope/src/restart/debug_restart_prompt.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_confirm_sheet.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The app's servers, the one in use marked. Another one is handed to the
/// app after asking (`DevScopeConfig.switchEnvironment`), then the app
/// starts again on it. A QA build never offers production.
class DebugEnvironmentScreen extends StatefulWidget {
  const DebugEnvironmentScreen({super.key, this.restart, this.closeApp});

  /// [DebugAppRestart.instance] when null.
  final DebugAppRestart? restart;

  /// [DebugPlatform.closeApp] when null.
  final VoidCallback? closeApp;

  /// The longest wait for the app to switch.
  static const Duration switchTimeout = Duration(seconds: 30);

  @override
  State<DebugEnvironmentScreen> createState() => _DebugEnvironmentScreenState();
}

class _DebugEnvironmentScreenState extends State<DebugEnvironmentScreen>
    with DebugDarkModeWhileOpen {
  final DevScopeConfig config = DebugKitRuntime.config;
  DebugAppRestart get restart => widget.restart ?? DebugAppRestart.instance;

  /// The one being switched to.
  String? pendingName;

  /// The one switched to; the app must start again to use it.
  String? switchedName;

  /// Whether the app did not answer in time: it may still switch.
  bool isUncertain = false;

  Future<void> confirmAndSwitch(DebugKitEnvironmentInfo environment) async {
    final switchEnvironment = config.switchEnvironment;
    if (switchEnvironment == null) return;
    final isConfirmed = await DkBottomSheet.show<bool>(
      context: context,
      isScrollControlled: true,
      child: DebugConfirmSheet(
        title: 'Switch to ${environment.name}?',
        message:
            '${debugIsProductionEnvironment(environment, config) ? 'This is production: what you do '
                      'there is real. ' : ''}'
            'The app starts again on it. A sign-in on the server in use '
            'does not work there.',
        confirmLabel: 'Switch',
      ),
    );
    if (isConfirmed != true || !mounted) return;
    setState(() {
      pendingName = environment.name;
      isUncertain = false;
    });
    final restart = this.restart;
    var isSwitched = false;
    var hasTimedOut = false;
    try {
      await Future.sync(
        () => switchEnvironment(environment),
      ).timeout(DebugEnvironmentScreen.switchTimeout);
      isSwitched = true;
    } catch (error, stackTrace) {
      hasTimedOut = error is TimeoutException;
      config.talker.warning(
        'Environment: the app could not switch to ${environment.name}',
        SensitiveDataRedactor.standard.redactText('$error'),
        stackTrace,
      );
    }
    if (mounted) {
      setState(() {
        pendingName = null;
        if (isSwitched) switchedName = environment.name;
        isUncertain = hasTimedOut;
      });
      if (!isSwitched && !hasTimedOut) {
        DkToast.showError(context, 'Not switched (the Logs say why)');
      }
    }
    // Also when the panel was closed meanwhile: the app is half switched
    // until it starts again.
    if (isSwitched && restart.isHandled) restart.restart();
  }

  @override
  Widget build(BuildContext context) {
    final currentName =
        switchedName ?? debugReadEnvironment(config)?.name ?? '';
    return PopScope(
      canPop: pendingName == null,
      child: DkPanelPage(
        title: const DkText('Environment', style: DkTextStyle.titleLg),
        body: ListView(
          padding: DkSpacing.space4.allInsets,
          children: [
            if (isUncertain) ...[
              const DkText(
                'The app took too long: it may have switched or not. Start '
                'it again, then check here which server is in use.',
                color: DkTextColor.warning,
                style: DkTextStyle.bodyMedium,
              ),
              DkSpacing.verticalSpaceMd,
            ],
            if (switchedName != null || isUncertain) ...[
              DebugRestartPrompt(
                restart: restart,
                closeApp: widget.closeApp ?? DebugPlatform.closeApp,
                reason: 'parts of it still talk to the server before',
              ),
              DkSpacing.verticalSpaceMd,
            ],
            for (final environment in config.environments) ...[
              _EnvironmentCard(
                environment: environment,
                isInUse: environment.name == currentName,
                isPending: environment.name == pendingName,
                isProduction: debugIsProductionEnvironment(environment, config),
                isRefused:
                    DebugQaPolicy.productionRefusal(environment, config) !=
                    null,
                onSwitch: pendingName == null
                    ? () => confirmAndSwitch(environment)
                    : null,
              ),
              DkSpacing.verticalSpaceMd,
            ],
          ],
        ),
      ),
    );
  }
}

class _EnvironmentCard extends StatelessWidget {
  const _EnvironmentCard({
    required this.environment,
    required this.isInUse,
    required this.isPending,
    required this.isProduction,
    required this.isRefused,
    required this.onSwitch,
  });

  final DebugKitEnvironmentInfo environment;
  final bool isInUse;
  final bool isPending;
  final bool isProduction;

  /// Production, in a QA build.
  final bool isRefused;
  final VoidCallback? onSwitch;

  @override
  Widget build(BuildContext context) => DebugSectionCard(
    title: environment.name,
    icon: isInUse ? Icons.check_circle_outline : Icons.dns_outlined,
    iconColor: isInUse
        ? DkColors.success
        : isProduction
        ? DkColors.error
        : DkColors.info,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (environment.baseUrl.isNotEmpty) ...[
          DkText(environment.baseUrl, style: DkTextStyle.caption),
          DkSpacing.verticalSpaceSm,
        ],
        if (isInUse)
          const DkText('In use', style: DkTextStyle.bodyMedium)
        else if (isRefused)
          const DkText(
            'Production: not in a QA build.',
            style: DkTextStyle.bodyMedium,
          )
        else
          DkButton.secondary(
            text: 'Switch to ${environment.name}',
            isFullWidth: true,
            isLoading: isPending,
            onPressed: onSwitch,
          ),
      ],
    ),
  );
}
