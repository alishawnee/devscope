import 'package:devscope/src/app_info/debug_app_info_rows.dart';
import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// One line at the top of the debug home: the version, build number,
/// environment and commit, so a tester always knows which build they test.
class DebugBuildHeader extends StatefulWidget {
  const DebugBuildHeader({super.key, this.packageInfo});

  /// Read from the platform when null.
  final Future<PackageInfo>? packageInfo;

  @override
  State<DebugBuildHeader> createState() => _DebugBuildHeaderState();
}

class _DebugBuildHeaderState extends State<DebugBuildHeader> {
  late final Future<PackageInfo> packageInfoFuture =
      widget.packageInfo ?? PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: packageInfoFuture,
      builder: (context, snapshot) {
        final packageInfo = snapshot.data;
        final parts = [
          if (packageInfo != null)
            'v${packageInfo.version} (${packageInfo.buildNumber})',
          debugEnvironmentSummary(
            debugReadEnvironment(DebugKitRuntime.config) ??
                debugUnknownEnvironment,
          ),
          if (debugGitCommit.isNotEmpty) debugGitCommit,
        ];
        return DkText(
          parts.join(' · '),
          color: DkTextColor.tertiary,
          textAlign: TextAlign.center,
          style: DkTextStyle.caption,
        );
      },
    );
  }
}
