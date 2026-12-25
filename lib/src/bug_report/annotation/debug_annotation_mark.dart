import 'dart:ui';

/// How a drag on the screenshot marks it.
enum DebugAnnotationTool {
  /// A free-hand red line, to point at the problem.
  draw,

  /// A solid black box, to hide personal data before the report is shared.
  hide;

  String get label => switch (this) {
    draw => 'Draw',
    hide => 'Hide',
  };
}

/// One mark on the bug report screenshot. Its points are fractions of the
/// image's width and height (0 to 1), so the same marks paint on the small
/// preview and on the full-size image.
sealed class DebugAnnotationMark {
  const DebugAnnotationMark();
}

/// A free-hand line through [points].
class DebugAnnotationStroke extends DebugAnnotationMark {
  const DebugAnnotationStroke(this.points);

  final List<Offset> points;
}

/// A solid box from [start] to [end] (any two opposite corners).
class DebugAnnotationBox extends DebugAnnotationMark {
  const DebugAnnotationBox(this.start, this.end);

  final Offset start;
  final Offset end;

  Rect get rect => Rect.fromPoints(start, end);
}
