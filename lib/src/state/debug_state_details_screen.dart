import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/state/widgets/debug_state_entry_tile.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_code_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One piece of state's last values (masked), newest first, each copyable.
class DebugStateDetailsScreen extends StatefulWidget {
  const DebugStateDetailsScreen({super.key, required this.entry});

  final DebugStateEntry entry;

  @override
  State<DebugStateDetailsScreen> createState() =>
      _DebugStateDetailsScreenState();
}

class _DebugStateDetailsScreenState extends State<DebugStateDetailsScreen>
    with DebugDarkModeWhileOpen {
  Future<void> copyValue(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    DkToast.showSuccess(context, 'Value copied');
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    return DkPanelPage(
      title: DkText(
        entry.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DkTextStyle.titleLg,
      ),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DkText(
            'Changed ${entry.updateCount} times since '
            '${entry.firstSeenAt.toLocal()}',
            color: DkTextColor.tertiary,
            style: DkTextStyle.caption,
          ),
          for (final change in entry.changes.reversed) ...[
            DkSpacing.verticalSpaceMd,
            DebugSectionCard(
              title:
                  '${change.status.label} · '
                  '${change.at.toLocal().toIso8601String().split('T').last}',
              icon: Icons.history,
              iconColor: debugStateStatusColor(change.status),
              trailing: DkIconButton.sm(
                icon: Icons.copy,
                tooltip: 'Copy this value',
                iconColor: DkColors.white,
                onPressed: () => copyValue(change.summary),
              ),
              child: DebugCodeBlock(content: change.summary),
            ),
            if (change.stackTrace case final stackTrace?) ...[
              DkSpacing.verticalSpaceSm,
              DebugSectionCard(
                title: 'Stack trace',
                icon: Icons.layers_outlined,
                iconColor: debugStateStatusColor(change.status),
                child: DebugCodeBlock(content: stackTrace),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
