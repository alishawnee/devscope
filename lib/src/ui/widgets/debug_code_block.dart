import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// [content] in a monospaced, selectable block (a body, a stack trace).
class DebugCodeBlock extends StatelessWidget {
  const DebugCodeBlock({super.key, required this.content, this.textColor});

  final String content;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(DkSpacing.space3),
      decoration: BoxDecoration(
        color: DkColors.gray950,
        borderRadius: DkRadius.md,
      ),
      child: SelectableText(
        content,
        contextMenuBuilder: debugPanelContextMenu,
        style: DkTypography.code.copyWith(color: textColor ?? DkColors.gray100),
      ),
    );
  }
}
