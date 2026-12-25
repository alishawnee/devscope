import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:devscope/src/bug_report/annotation/debug_annotation_mark.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:flutter/rendering.dart';

/// Paints [marks] over a screenshot of any [Size]: red lines and black
/// boxes, scaled from their 0 to 1 coordinates.
class DebugAnnotationPainter extends CustomPainter {
  const DebugAnnotationPainter(this.marks);

  final List<DebugAnnotationMark> marks;

  /// The line width as a share of the image's shorter side, so a line keeps
  /// its weight on the full-size image.
  static const double _strokeWidthFraction = 0.008;

  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = DkColors.error
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = size.shortestSide * _strokeWidthFraction;
    final boxPaint = Paint()..color = DkColors.black;

    Offset scaled(Offset point) =>
        Offset(point.dx * size.width, point.dy * size.height);

    for (final mark in marks) {
      switch (mark) {
        case DebugAnnotationStroke(:final points):
          if (points.isEmpty) continue;
          final path = Path()
            ..moveTo(scaled(points.first).dx, scaled(points.first).dy);
          for (final point in points.skip(1)) {
            final scaledPoint = scaled(point);
            path.lineTo(scaledPoint.dx, scaledPoint.dy);
          }
          canvas.drawPath(path, strokePaint);
        case DebugAnnotationBox(:final rect):
          canvas.drawRect(
            Rect.fromPoints(scaled(rect.topLeft), scaled(rect.bottomRight)),
            boxPaint,
          );
      }
    }
  }

  @override
  bool shouldRepaint(DebugAnnotationPainter oldDelegate) =>
      oldDelegate.marks != marks;
}

/// [screenshot] with [marks] painted on it at full size, as a PNG.
Future<Uint8List> composeDebugAnnotatedScreenshot(
  ui.Image screenshot,
  List<DebugAnnotationMark> marks,
) async {
  final size = Size(screenshot.width.toDouble(), screenshot.height.toDouble());
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImage(screenshot, Offset.zero, Paint());
  DebugAnnotationPainter(marks).paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(screenshot.width, screenshot.height);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}
