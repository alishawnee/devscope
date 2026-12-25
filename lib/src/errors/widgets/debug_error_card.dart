import 'package:devscope/src/errors/debug_error_entry.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_code_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One error: its kind and time, message, exception and stack trace, with
/// a copy button.
class DebugErrorCard extends StatelessWidget {
  const DebugErrorCard({super.key, required this.entry});

  final DebugErrorEntry entry;

  Future<void> copyEntry(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: entry.toCopyText()));
    if (!context.mounted) return;
    DkToast.showSuccess(context, 'Error copied');
  }

  @override
  Widget build(BuildContext context) {
    return DebugSectionCard(
      title: '${entry.kind} · ${entry.time.toLocal()}',
      icon: Icons.error_outline,
      iconColor: DkColors.error,
      trailing: DkIconButton.sm(
        icon: Icons.copy,
        tooltip: 'Copy error',
        iconColor: DkColors.white,
        onPressed: () => copyEntry(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DkText(entry.message, style: DkTextStyle.bodyMedium),
          if (entry.exceptionText case final exception?) ...[
            DkSpacing.verticalSpaceSm,
            DkText(exception, style: DkTextStyle.code),
          ],
          if (entry.stackTraceText case final stackTrace?) ...[
            DkSpacing.verticalSpaceSm,
            DebugCodeBlock(content: stackTrace),
          ],
        ],
      ),
    );
  }
}
