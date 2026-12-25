import 'dart:async';

import 'package:devscope/src/app_info/debug_app_info_rows.dart';
import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/current_user/debug_current_user_rows.dart';
import 'package:devscope/src/device/debug_device_identity.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_rows_text.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

enum _UserStatus { reading, signedIn, signedOut, failed }

/// The signed-in user as `DevScopeConfig.currentUser` gives it, masked,
/// copied in one tap with the device and the app's version, for a ticket.
class DebugCurrentUserScreen extends StatefulWidget {
  const DebugCurrentUserScreen({super.key, this.identityReader});

  /// The platform's when null.
  final DebugDeviceIdentityReader? identityReader;

  /// How long the app has to give its user.
  static const Duration readTimeout = Duration(seconds: 10);

  @override
  State<DebugCurrentUserScreen> createState() => _DebugCurrentUserScreenState();
}

class _DebugCurrentUserScreenState extends State<DebugCurrentUserScreen>
    with DebugDarkModeWhileOpen {
  _UserStatus status = _UserStatus.reading;
  Map<String, String> rows = const {};
  DebugDeviceIdentity identity = const DebugDeviceIdentity();

  /// Read once: the device does not change.
  late final Future<DebugDeviceIdentity> identityRead =
      (widget.identityReader ?? DebugDeviceIdentityReader()).read();

  /// Counts the reads, so a slow one does not replace a newer one.
  int readCount = 0;

  @override
  void initState() {
    super.initState();
    unawaited(load());
    unawaited(loadIdentity());
  }

  Future<void> loadIdentity() async {
    final read = await identityRead;
    if (mounted) setState(() => identity = read);
  }

  Future<void> load() async {
    final read = ++readCount;
    if (status != _UserStatus.reading) {
      setState(() => status = _UserStatus.reading);
    }
    final readUser = DebugKitRuntime.config.currentUser;
    var newStatus = _UserStatus.failed;
    var newRows = const <String, String>{};
    try {
      final user = readUser == null
          ? null
          : await Future.sync(
              readUser,
            ).timeout(DebugCurrentUserScreen.readTimeout);
      newStatus = user == null ? _UserStatus.signedOut : _UserStatus.signedIn;
      if (user != null) newRows = debugCurrentUserRows(user);
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.warning(
        'Debug kit: DevScopeConfig.currentUser failed',
        SensitiveDataRedactor.standard.redactText('$error'),
        stackTrace,
      );
    }
    if (!mounted || read != readCount) return;
    setState(() {
      status = newStatus;
      rows = newRows;
    });
  }

  Future<void> copyUser() async {
    final userText = switch (status) {
      _UserStatus.signedIn => debugRowsText(rows),
      _UserStatus.signedOut => 'User: not signed in',
      _ => 'User: the app could not give it',
    };
    final appText = debugRowsText(await _readAppRows());
    await Clipboard.setData(ClipboardData(text: '$appText\n$userText'));
    if (!mounted) return;
    DkToast.showSuccess(context, 'Copied (masked)');
  }

  /// What a ticket needs next to the user; without the version when the
  /// platform cannot give it.
  Future<Map<String, String>> _readAppRows() async {
    final environment =
        debugReadEnvironment(DebugKitRuntime.config) ?? debugUnknownEnvironment;
    PackageInfo? packageInfo;
    try {
      packageInfo = await PackageInfo.fromPlatform().timeout(
        DebugDeviceIdentityReader.defaultTimeout,
      );
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.warning(
        'Debug kit: the app version could not be read',
        error,
        stackTrace,
      );
    }
    // Still being read when the tester is quick: a copy without the model
    // would not say so.
    final device = await identityRead;
    return {
      if (packageInfo != null)
        'App':
            '${packageInfo.appName} ${packageInfo.version} '
            '(${packageInfo.buildNumber})',
      'Environment': debugEnvironmentSummary(environment),
      'System':
          '${DebugPlatform.operatingSystem} '
          '${DebugPlatform.operatingSystemVersion}',
      ...device.rows,
    };
  }

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText('Current user', style: DkTextStyle.titleLg),
      actions: [
        DkIconButton.sm(
          icon: Icons.refresh,
          tooltip: 'Reload',
          iconColor: DkColors.white,
          onPressed: load,
        ),
      ],
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugSectionCard(
            title: 'Signed in as',
            icon: Icons.person_outline,
            iconColor: DkColors.info,
            child: switch (status) {
              _UserStatus.signedIn => DebugKeyValueBlock(entries: rows),
              _UserStatus.reading => const _DebugUserNote('Reading…'),
              _UserStatus.signedOut => const _DebugUserNote('Not signed in.'),
              _UserStatus.failed => const _DebugUserNote(
                'The app could not give its user (see Logs).',
              ),
            },
          ),
          if (identity.rows.isNotEmpty) ...[
            DkSpacing.verticalSpaceMd,
            DebugSectionCard(
              title: 'On this device',
              icon: Icons.phone_android,
              iconColor: DkColors.accent,
              child: DebugKeyValueBlock(entries: identity.rows),
            ),
          ],
          if (status != _UserStatus.reading) ...[
            DkSpacing.verticalSpaceLg,
            DkButton.primary(
              text: 'Copy for a ticket',
              icon: Icons.copy,
              isFullWidth: true,
              onPressed: copyUser,
            ),
          ],
        ],
      ),
    );
  }
}

class _DebugUserNote extends StatelessWidget {
  const _DebugUserNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      DkText(text, color: DkTextColor.tertiary, style: DkTextStyle.caption);
}
