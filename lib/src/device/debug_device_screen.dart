import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/device/debug_device_identity.dart';
import 'package:devscope/src/device/debug_device_rows.dart';
import 'package:devscope/src/device/debug_power_and_network.dart';
import 'package:devscope/src/device/debug_system_rows.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/shared/debug_rows_text.dart';
import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// The device: system, screen and accessibility settings, and the status of
/// each permission the app asks for, with a button to its settings. The
/// model (and iOS's vendor id) comes from [DebugDeviceIdentityReader],
/// network and battery from [DebugPowerAndNetworkReader].
class DebugDeviceScreen extends StatefulWidget {
  const DebugDeviceScreen({
    super.key,
    this.powerAndNetworkReader,
    this.identityReader,
  });

  /// The platform's when null.
  final DebugPowerAndNetworkReader? powerAndNetworkReader;

  /// The platform's when null.
  final DebugDeviceIdentityReader? identityReader;

  @override
  State<DebugDeviceScreen> createState() => _DebugDeviceScreenState();
}

class _DebugDeviceScreenState extends State<DebugDeviceScreen>
    with DebugDarkModeWhileOpen {
  Map<String, String> permissionRows = const {};
  Map<String, String> powerAndNetworkRows = const {};
  DebugDeviceIdentity identity = const DebugDeviceIdentity();

  /// The last reading, for a copy made before it ends.
  Future<Map<String, String>>? powerAndNetworkRead;

  /// Read once: the device does not change.
  late final Future<DebugDeviceIdentity> identityRead =
      (widget.identityReader ?? DebugDeviceIdentityReader()).read();

  @override
  void initState() {
    super.initState();
    // Read once the first frame is built.
    Future(() {
      if (mounted) loadPermissions();
      if (mounted) loadPowerAndNetwork();
      if (mounted) loadIdentity();
    });
  }

  Future<void> loadIdentity() async {
    final read = await identityRead;
    if (mounted) setState(() => identity = read);
  }

  Map<String, String> get systemRows => debugSystemRows(
    operatingSystem: DebugPlatform.operatingSystem,
    operatingSystemVersion: DebugPlatform.operatingSystemVersion,
    processorCount: DebugPlatform.processorCount,
    platformLocale: DebugPlatform.localeName,
    dartVersion: DebugPlatform.dartVersion,
  );

  Map<String, String> screenRowsOf(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return {
      ...debugDeviceRows(
        mediaQuery: mediaQuery,
        operatingSystem: DebugPlatform.operatingSystem,
        operatingSystemVersion: DebugPlatform.operatingSystemVersion,
        appLocale: Localizations.localeOf(context),
        appBrightness: debugAppBrightness(context),
      )..remove('System'),
      ...debugScreenDetailRows(mediaQuery),
    };
  }

  Future<void> copyRows() async {
    final screenRows = screenRowsOf(context);
    // Still being read when the tester is quick: a copy without them would
    // not say so.
    final device = await identityRead;
    final powerRows = await powerAndNetworkRead;
    await Clipboard.setData(
      ClipboardData(
        text: debugRowsText({
          ...device.rows,
          ...systemRows,
          ...?powerRows,
          ...screenRows,
        }),
      ),
    );
    if (!mounted) return;
    DkToast.showSuccess(context, 'Device info copied');
  }

  Future<void> loadPowerAndNetwork() async {
    final read = powerAndNetworkRead =
        (widget.powerAndNetworkReader ?? DebugPowerAndNetworkReader())
            .readRows();
    final rows = await read;
    if (mounted) setState(() => powerAndNetworkRows = rows);
  }

  Future<void> reload() async {
    await Future.wait([loadPermissions(), loadPowerAndNetwork()]);
  }

  Future<void> loadPermissions() async {
    final rows = <String, String>{};
    final permissions =
        DebugKitRuntime.config.permissions ?? debugDefaultPermissions;
    for (final permission in permissions.entries) {
      try {
        rows[permission.key] = debugPermissionLabel(
          await permission.value.status,
        );
      } catch (error, stackTrace) {
        // A simulator, a desktop or a test has no permission plugin.
        DebugKitRuntime.talker.debug(
          'Device: the ${permission.key} permission could not be read',
          error,
          stackTrace,
        );
        rows[permission.key] = 'unknown';
      }
    }
    if (mounted) setState(() => permissionRows = rows);
  }

  Future<void> openSettings() async {
    await openAppSettings();
  }

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText('Device', style: DkTextStyle.titleLg),
      actions: [
        DkIconButton.sm(
          icon: Icons.copy_all_rounded,
          tooltip: 'Copy the device info',
          iconColor: DkColors.white,
          onPressed: copyRows,
        ),
        DkIconButton.sm(
          icon: Icons.refresh,
          tooltip: 'Reload',
          iconColor: DkColors.white,
          onPressed: reload,
        ),
      ],
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugSectionCard(
            title: 'System',
            icon: Icons.phone_android,
            iconColor: DkColors.info,
            child: DebugKeyValueBlock(
              entries: {...identity.rows, ...systemRows},
            ),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Network and battery',
            icon: Icons.battery_charging_full,
            iconColor: DkColors.success,
            child: DebugKeyValueBlock(entries: powerAndNetworkRows),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Screen',
            icon: Icons.fit_screen_outlined,
            iconColor: DkColors.info,
            child: DebugKeyValueBlock(entries: screenRowsOf(context)),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Permissions',
            icon: Icons.privacy_tip_outlined,
            iconColor: DkColors.warning,
            trailing: DkIconButton.sm(
              icon: Icons.settings_outlined,
              tooltip: 'Open the app settings',
              iconColor: DkColors.white,
              onPressed: openSettings,
            ),
            child: permissionRows.isEmpty
                ? const DkText('Loading…', style: DkTextStyle.caption)
                : DebugKeyValueBlock(entries: permissionRows),
          ),
        ],
      ),
    );
  }
}
