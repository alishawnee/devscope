import 'package:devscope/src/app_info/debug_app_info_rows.dart';
import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Version, build number, environment, base URL, commit and build date of
/// the running app, copyable for a bug report.
class DebugAppInfoScreen extends StatefulWidget {
  const DebugAppInfoScreen({super.key, this.readPackageInfo});

  /// The platform's when null.
  final Future<PackageInfo> Function()? readPackageInfo;

  /// How long the platform has to give the version.
  static const Duration readTimeout = Duration(seconds: 2);

  @override
  State<DebugAppInfoScreen> createState() => _DebugAppInfoScreenState();
}

class _DebugAppInfoScreenState extends State<DebugAppInfoScreen>
    with DebugDarkModeWhileOpen {
  late final Future<PackageInfo?> packageInfoFuture = readPackageInfo();

  /// Null when the platform cannot give it, which is logged.
  Future<PackageInfo?> readPackageInfo() async {
    try {
      return await (widget.readPackageInfo ?? PackageInfo.fromPlatform)()
          .timeout(DebugAppInfoScreen.readTimeout);
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.warning(
        'App info: the version could not be read',
        error,
        stackTrace,
      );
      return null;
    }
  }

  Future<void> copyRows(Map<String, String> rows) async {
    await Clipboard.setData(
      ClipboardData(
        text: [
          for (final row in rows.entries) '${row.key}: ${row.value}',
        ].join('\n'),
      ),
    );
    if (!mounted) return;
    DkToast.showSuccess(context, 'App info copied');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo?>(
      future: packageInfoFuture,
      builder: (context, snapshot) {
        final packageInfo = snapshot.data;
        final hasFailed =
            packageInfo == null &&
            snapshot.connectionState == ConnectionState.done;
        final rows = packageInfo == null
            ? const <String, String>{}
            : debugAppInfoRows(
                packageInfo: packageInfo,
                environment:
                    debugReadEnvironment(DebugKitRuntime.config) ??
                    debugUnknownEnvironment,
                dartVersion: DebugPlatform.dartVersion,
              );
        return DkPanelPage(
          title: const DkText('App info', style: DkTextStyle.titleLg),
          actions: [
            DkIconButton.sm(
              icon: Icons.copy_all_rounded,
              tooltip: 'Copy app info',
              iconColor: DkColors.white,
              onPressed: rows.isEmpty ? null : () => copyRows(rows),
            ),
          ],
          body: ListView(
            padding: DkSpacing.space4.allInsets,
            children: [
              DebugSectionCard(
                title: 'This build',
                icon: Icons.info_outline,
                iconColor: DkColors.info,
                child: hasFailed
                    ? const DkText(
                        'The app version could not be read (see Logs).',
                        color: DkTextColor.tertiary,
                        style: DkTextStyle.caption,
                      )
                    : DebugKeyValueBlock(entries: rows),
              ),
            ],
          ),
        );
      },
    );
  }
}
