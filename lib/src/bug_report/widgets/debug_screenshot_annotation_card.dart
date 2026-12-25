import 'dart:ui' as ui;

import 'package:devscope/src/bug_report/annotation/debug_annotation_mark.dart';
import 'package:devscope/src/bug_report/widgets/debug_screenshot_editor.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The bug report's screenshot card: the tools (draw, hide), undo and
/// clear, and the editable screenshot.
class DebugScreenshotAnnotationCard extends StatelessWidget {
  const DebugScreenshotAnnotationCard({
    super.key,
    required this.screenshot,
    required this.marks,
    required this.tool,
    required this.onToolSelected,
    required this.onMarkAdded,
    required this.onUndo,
    required this.onClear,
  });

  final ui.Image screenshot;
  final List<DebugAnnotationMark> marks;
  final DebugAnnotationTool tool;
  final ValueChanged<DebugAnnotationTool> onToolSelected;
  final ValueChanged<DebugAnnotationMark> onMarkAdded;
  final VoidCallback onUndo;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return DebugSectionCard(
      title: 'Screenshot',
      icon: Icons.screenshot_monitor_outlined,
      iconColor: DkColors.info,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DkIconButton.sm(
            icon: Icons.undo,
            tooltip: 'Undo the last mark',
            iconColor: DkColors.white,
            onPressed: marks.isEmpty ? null : onUndo,
          ),
          DkIconButton.sm(
            icon: Icons.layers_clear_outlined,
            tooltip: 'Clear the marks',
            iconColor: DkColors.white,
            onPressed: marks.isEmpty ? null : onClear,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DebugChoiceChips<DebugAnnotationTool>(
            choices: DebugAnnotationTool.values,
            selectedChoice: tool,
            labelOf: (annotationTool) => annotationTool.label,
            onSelected: onToolSelected,
          ),
          DkSpacing.verticalSpaceSm,
          const DkText(
            'Drag to draw, or pick Hide and drag over personal data to cover it.',
            style: DkTextStyle.caption,
          ),
          DkSpacing.verticalSpaceSm,
          Center(
            child: FractionallySizedBox(
              widthFactor: 0.7,
              child: DebugScreenshotEditor(
                screenshot: screenshot,
                marks: marks,
                tool: tool,
                onMarkAdded: onMarkAdded,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
