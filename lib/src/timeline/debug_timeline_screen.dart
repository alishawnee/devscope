import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/timeline/widgets/debug_timeline_event_tile.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// What the tester did, newest first: screens, taps, calls, errors and app
/// state changes, with a filter by kind, copy and clear.
class DebugTimelineScreen extends StatefulWidget {
  const DebugTimelineScreen({super.key, this.timeline});

  /// [DebugTimeline.instance] when null.
  final DebugTimeline? timeline;

  @override
  State<DebugTimelineScreen> createState() => _DebugTimelineScreenState();
}

class _DebugTimelineScreenState extends State<DebugTimelineScreen>
    with DebugDarkModeWhileOpen {
  DebugTimelineEventKind? selectedKind;

  DebugTimeline get timeline => widget.timeline ?? DebugTimeline.instance;

  Future<void> copyTimeline() async {
    await Clipboard.setData(ClipboardData(text: timeline.toText()));
    if (!mounted) return;
    DkToast.showSuccess(context, 'Timeline copied');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: timeline,
      builder: (context, _) {
        final events = [
          for (final event in timeline.newestFirst)
            if (selectedKind == null || event.kind == selectedKind) event,
        ];
        return DkPanelPage(
          title: const DkText('Timeline', style: DkTextStyle.titleLg),
          actions: [
            DkIconButton.sm(
              icon: Icons.copy_all_rounded,
              tooltip: 'Copy the timeline',
              iconColor: DkColors.white,
              onPressed: timeline.events.isEmpty ? null : copyTimeline,
            ),
            DkIconButton.sm(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Clear the timeline',
              iconColor: DkColors.white,
              onPressed: timeline.events.isEmpty ? null : timeline.clear,
            ),
          ],
          body: Column(
            children: [
              Padding(
                padding: DkSpacing.space4.allInsets,
                child: DebugChoiceChips<DebugTimelineEventKind?>(
                  choices: const [null, ...DebugTimelineEventKind.values],
                  selectedChoice: selectedKind,
                  labelOf: (kind) => kind?.label ?? 'All',
                  onSelected: (kind) => setState(() => selectedKind = kind),
                ),
              ),
              Expanded(
                child: events.isEmpty
                    ? const Center(
                        child: DkText(
                          'Nothing yet. Use the app, then come back.',
                          style: DkTextStyle.caption,
                        ),
                      )
                    : ListView.builder(
                        padding: DkSpacing.space4.horizontalInsets,
                        itemCount: events.length,
                        itemBuilder: (context, index) =>
                            DebugTimelineEventTile(event: events[index]),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
