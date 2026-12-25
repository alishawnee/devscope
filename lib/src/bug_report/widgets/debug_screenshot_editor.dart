import 'dart:ui' as ui;

import 'package:devscope/src/bug_report/annotation/debug_annotation_mark.dart';
import 'package:devscope/src/bug_report/annotation/debug_annotation_painter.dart';
import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, DragStartBehavior;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The bug report screenshot with its marks; a drag adds a line or a box,
/// depending on [tool].
class DebugScreenshotEditor extends StatefulWidget {
  const DebugScreenshotEditor({
    super.key,
    required this.screenshot,
    required this.marks,
    required this.tool,
    required this.onMarkAdded,
  });

  final ui.Image screenshot;
  final List<DebugAnnotationMark> marks;
  final DebugAnnotationTool tool;
  final ValueChanged<DebugAnnotationMark> onMarkAdded;

  @override
  State<DebugScreenshotEditor> createState() => _DebugScreenshotEditorState();
}

class _DebugScreenshotEditorState extends State<DebugScreenshotEditor> {
  /// How far a finger moves before it draws: a drag starts at twice this.
  static const double _dragTouchSlop = 2;

  List<Offset> strokePoints = const [];
  Offset? boxStart;
  Offset? boxEnd;

  DebugAnnotationMark? get markInProgress {
    if (widget.tool == DebugAnnotationTool.draw) {
      return strokePoints.isEmpty ? null : DebugAnnotationStroke(strokePoints);
    }
    final start = boxStart;
    final end = boxEnd;
    if (start == null || end == null) return null;
    return DebugAnnotationBox(start, end);
  }

  Offset fractionOf(Offset localPosition, Size size) => Offset(
    (localPosition.dx / size.width).clamp(0.0, 1.0),
    (localPosition.dy / size.height).clamp(0.0, 1.0),
  );

  void startMark(Offset point) => setState(() {
    strokePoints = [point];
    boxStart = point;
    boxEnd = point;
  });

  void extendMark(Offset point) => setState(() {
    strokePoints = [...strokePoints, point];
    boxEnd = point;
  });

  void finishMark() {
    final mark = markInProgress;
    setState(() {
      strokePoints = const [];
      boxStart = null;
      boxEnd = null;
    });
    if (mark != null) widget.onMarkAdded(mark);
  }

  @override
  Widget build(BuildContext context) {
    final inProgress = markInProgress;
    return AspectRatio(
      aspectRatio: widget.screenshot.width / widget.screenshot.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          // The page scrolls after a finger moves a few pixels up or down; a
          // drag starts sooner here, so it draws instead of scrolling.
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(
              gestureSettings: const DeviceGestureSettings(
                touchSlop: _dragTouchSlop,
              ),
            ),
            child: GestureDetector(
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (details) =>
                  startMark(fractionOf(details.localPosition, size)),
              onPanUpdate: (details) =>
                  extendMark(fractionOf(details.localPosition, size)),
              onPanEnd: (_) => finishMark(),
              child: CustomPaint(
                foregroundPainter: DebugAnnotationPainter([
                  ...widget.marks,
                  ?inProgress,
                ]),
                child: RawImage(image: widget.screenshot, fit: BoxFit.fill),
              ),
            ),
          );
        },
      ),
    );
  }
}
