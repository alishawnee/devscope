import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/debug_crash_sharer.dart';
import 'package:devscope/src/shared/debug_share_origin.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_code_block.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One crash: when and where, the message, the stack trace and the steps
/// before it; copy or share it.
class DebugCrashDetailsScreen extends StatefulWidget {
  const DebugCrashDetailsScreen({super.key, required this.crash, this.share});

  final DebugCrash crash;

  /// Shares the crash; the share sheet ([shareDebugCrash], anchored to the
  /// share button) when null.
  final Future<void> Function(DebugCrash crash)? share;

  @override
  State<DebugCrashDetailsScreen> createState() =>
      _DebugCrashDetailsScreenState();
}

class _DebugCrashDetailsScreenState extends State<DebugCrashDetailsScreen>
    with DebugDarkModeWhileOpen {
  final GlobalKey shareButtonKey = GlobalKey();

  Future<void> copyCrash() async {
    await Clipboard.setData(ClipboardData(text: widget.crash.toText()));
    if (!mounted) return;
    DkToast.showSuccess(context, 'Crash copied');
  }

  Future<void> shareCrash() async {
    try {
      final share = widget.share;
      if (share != null) {
        await share(widget.crash);
      } else {
        final origin = debugShareOriginOf(shareButtonKey.currentContext);
        await shareDebugCrash(widget.crash, sharePositionOrigin: origin);
      }
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.error(
        'The crash could not be shared',
        error,
        stackTrace,
      );
      if (mounted) DkToast.showError(context, 'The crash could not be shared');
    }
  }

  @override
  Widget build(BuildContext context) {
    final crash = widget.crash;
    return DkPanelPage(
      title: DkText(
        crash.errorType,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DkTextStyle.titleLg,
      ),
      actions: [
        DkIconButton.sm(
          icon: Icons.copy_all_rounded,
          tooltip: 'Copy the crash',
          iconColor: DkColors.white,
          onPressed: copyCrash,
        ),
        DkIconButton.sm(
          key: shareButtonKey,
          icon: Icons.ios_share,
          tooltip: 'Share the crash',
          iconColor: DkColors.white,
          onPressed: shareCrash,
        ),
      ],
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugSectionCard(
            title: 'Overview',
            icon: Icons.report_outlined,
            iconColor: DkColors.error,
            child: DebugKeyValueBlock(
              entries: {
                'When': crash.at.toLocal().toString(),
                'Source': crash.source.label,
                'Screen': crash.routeLocation,
                if (crash.occurrences > 1) ...{
                  'Repeated': '${crash.occurrences} times',
                  'Last time': crash.lastAt.toLocal().toString(),
                },
                if (crash.isFromPreviousRun) 'Run': 'previous run',
              },
            ),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Message',
            icon: Icons.notes,
            iconColor: DkColors.error,
            child: DebugCodeBlock(content: crash.message),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Stack trace',
            icon: Icons.layers_outlined,
            iconColor: DkColors.warning,
            child: DebugCodeBlock(content: crash.stackTrace),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Steps before the crash',
            icon: Icons.timeline,
            iconColor: DkColors.info,
            child: DebugCodeBlock(
              content: crash.timelineLines.isEmpty
                  ? '(none recorded)'
                  : crash.timelineLines.join('\n'),
            ),
          ),
        ],
      ),
    );
  }
}
