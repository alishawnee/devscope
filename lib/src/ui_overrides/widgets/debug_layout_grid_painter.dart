import 'package:devscope/src/ui/dk_ui.dart';
import 'package:flutter/rendering.dart';

/// A grid on the design system's spacing unit (`DkSpacing.space2`), with a
/// stronger line every fourth, to check alignment and spacing.
class DebugLayoutGridPainter extends CustomPainter {
  const DebugLayoutGridPainter();

  static const double cellSize = DkSpacing.space2;
  static const int majorLineEvery = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final minorPaint = Paint()
      ..color = DkColors.error.withValues(alpha: 0.15)
      ..strokeWidth = DkBorderWidth.thin;
    final majorPaint = Paint()
      ..color = DkColors.error.withValues(alpha: 0.35)
      ..strokeWidth = DkBorderWidth.thin;

    var lineIndex = 0;
    for (var x = 0.0; x <= size.width; x += cellSize) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        lineIndex % majorLineEvery == 0 ? majorPaint : minorPaint,
      );
      lineIndex++;
    }
    lineIndex = 0;
    for (var y = 0.0; y <= size.height; y += cellSize) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        lineIndex % majorLineEvery == 0 ? majorPaint : minorPaint,
      );
      lineIndex++;
    }
  }

  @override
  bool shouldRepaint(DebugLayoutGridPainter oldDelegate) => false;
}
