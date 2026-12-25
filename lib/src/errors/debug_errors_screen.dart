import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/errors/debug_error_entry.dart';
import 'package:devscope/src/errors/widgets/debug_error_card.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// Every error the app recorded (uncaught Flutter and platform errors, and
/// errors logged through `Logger`), newest first, live, with stack traces.
///
/// Buttons that raise test errors come back with a crash reporter, where
/// they prove the errors reach it; on their own they only printed fake
/// errors that looked like real ones.
class DebugErrorsScreen extends StatefulWidget {
  const DebugErrorsScreen({super.key, this.talker});

  /// [DevScope.talker]'s Talker when null.
  final Talker? talker;

  @override
  State<DebugErrorsScreen> createState() => _DebugErrorsScreenState();
}

class _DebugErrorsScreenState extends State<DebugErrorsScreen>
    with DebugDarkModeWhileOpen {
  Talker get talker => widget.talker ?? DebugKitRuntime.talker;

  /// The entries masked so far, by their log line.
  final Expando<DebugErrorEntry> _maskedEntries = Expando();

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText('Errors', style: DkTextStyle.titleLg),
      body: StreamBuilder<TalkerData>(
        stream: talker.stream,
        builder: (context, _) {
          final entries = DebugErrorEntry.fromHistory(
            talker.history,
            cache: _maskedEntries,
          );
          return ListView(
            padding: DkSpacing.space4.allInsets,
            children: [
              if (entries.isEmpty)
                const DkText(
                  'No errors recorded.',
                  color: DkTextColor.tertiary,
                  textAlign: TextAlign.center,
                  style: DkTextStyle.body,
                )
              else
                for (final entry in entries) ...[
                  DebugErrorCard(entry: entry),
                  DkSpacing.verticalSpaceMd,
                ],
            ],
          );
        },
      ),
    );
  }
}
