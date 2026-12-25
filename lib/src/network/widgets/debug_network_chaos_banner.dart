import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A warning strip shown while the debug network chaos changes requests, so
/// a tester never mistakes an injected fault for a real one.
class DebugNetworkChaosBanner extends StatelessWidget {
  const DebugNetworkChaosBanner({super.key, required this.onTap});

  final VoidCallback onTap;

  static const String message =
      'Network chaos is on: requests are delayed, failed or mocked. Tap to change.';

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DkColors.warning,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: DkSpacing.space4,
            vertical: DkSpacing.space2,
          ),
          child: Row(
            children: [
              Icon(Icons.bolt, color: DkColors.gray900, size: DkIconSize.sm),
              DkSpacing.horizontalSpaceSm,
              const Expanded(
                child: DkText(
                  message,
                  customColor: DkColors.gray900,
                  style: DkTextStyle.smallMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
