import 'dart:async';

import 'package:devscope/src/clock/debug_clock.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Moves the app's time ([DebugClock]) forward, back or to a chosen date.
class DebugClockScreen extends StatefulWidget {
  const DebugClockScreen({super.key, this.clock});

  /// [DebugClock.instance] when null.
  final DebugClock? clock;

  /// The moves offered; each tap adds up.
  static const Map<String, Duration> moves = {
    '+5 min': Duration(minutes: 5),
    '+1 h': Duration(hours: 1),
    '+1 day': Duration(days: 1),
    '+7 days': Duration(days: 7),
    '+30 days': Duration(days: 30),
    '+1 year': Duration(days: 365),
    '-1 h': Duration(hours: -1),
    '-1 day': Duration(days: -1),
    '-30 days': Duration(days: -30),
  };

  @override
  State<DebugClockScreen> createState() => _DebugClockScreenState();
}

class _DebugClockScreenState extends State<DebugClockScreen>
    with DebugDarkModeWhileOpen {
  static final DateTime _firstDate = DateTime(2000);
  static final DateTime _lastDate = DateTime(2100);

  Timer? ticker;

  DebugClock get clock => widget.clock ?? DebugClock.instance;

  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    ticker?.cancel();
    super.dispose();
  }

  void move(String label) {
    try {
      clock.moveBy(DebugClockScreen.moves[label]!);
    } on ArgumentError {
      DkToast.showError(context, 'The clock moves a hundred years at most');
    }
  }

  /// A dialog is built under the app's navigator, outside the page's shell:
  /// it needs the panel's look, and the Material texts a `CupertinoApp` does
  /// not have.
  static Widget inPanelLook(BuildContext context, Widget? dialog) =>
      DebugPanelShell(
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(data: DkTheme.panel(), child: dialog!),
        ),
      );

  Future<void> pickTime() async {
    final now = clock.current;
    final date = await showDatePicker(
      context: context,
      useRootNavigator: false,
      builder: inPanelLook,
      initialDate: now.isBefore(_firstDate)
          ? _firstDate
          : now.isAfter(_lastDate)
          ? _lastDate
          : now,
      firstDate: _firstDate,
      lastDate: _lastDate,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      useRootNavigator: false,
      builder: inPanelLook,
      initialTime: TimeOfDay.fromDateTime(now),
    );
    if (time == null || !mounted) return;
    clock.moveTo(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: clock,
      builder: (context, _) => DkPanelPage(
        title: const DkText('Clock', style: DkTextStyle.titleLg),
        actions: [
          DkIconButton.sm(
            icon: Icons.restart_alt,
            tooltip: 'Back to the real time',
            iconColor: DkColors.white,
            onPressed: clock.isMoved ? clock.reset : null,
          ),
        ],
        body: ListView(
          padding: DkSpacing.space4.allInsets,
          children: [
            DebugSectionCard(
              title: 'Time in the app',
              icon: Icons.schedule,
              iconColor: DkColors.info,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DkText(_timeText(clock.current), style: DkTextStyle.titleLg),
                  DkText(
                    debugClockOffsetLabel(clock.offset),
                    color: clock.isMoved
                        ? DkTextColor.warning
                        : DkTextColor.tertiary,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
            DkSpacing.verticalSpaceMd,
            DebugSectionCard(
              title: 'Move it (each tap adds up)',
              icon: Icons.update,
              iconColor: DkColors.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DebugChoiceChips<String?>(
                    choices: DebugClockScreen.moves.keys.toList(),
                    selectedChoice: null,
                    labelOf: (label) => label!,
                    onSelected: (label) => move(label!),
                  ),
                  DkSpacing.verticalSpaceMd,
                  DkButton.secondary(
                    text: 'Pick a date and time',
                    icon: Icons.event,
                    isFullWidth: true,
                    onPressed: pickTime,
                  ),
                ],
              ),
            ),
            DkSpacing.verticalSpaceMd,
            const DkText(
              'Only what the app reads with DebugClock.now() moves. The '
              'server, the phone and running timers stay on the real time. '
              'Closing the app goes back to it.',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          ],
        ),
      ),
    );
  }

  static String _timeText(DateTime time) =>
      time.toLocal().toIso8601String().split('.').first.replaceFirst('T', ' ');
}
