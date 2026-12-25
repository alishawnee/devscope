import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Draws a circle under each finger on [child], for screen recordings of a
/// bug. Touches still reach the app.
class DebugTouchIndicatorLayer extends StatefulWidget {
  const DebugTouchIndicatorLayer({super.key, required this.child});

  final Widget child;

  static const double indicatorDiameter = 44;

  @override
  State<DebugTouchIndicatorLayer> createState() =>
      _DebugTouchIndicatorLayerState();
}

class _DebugTouchIndicatorLayerState extends State<DebugTouchIndicatorLayer> {
  final Map<int, Offset> touchPositions = {};

  void track(PointerEvent event) =>
      setState(() => touchPositions[event.pointer] = event.localPosition);

  void forget(PointerEvent event) =>
      setState(() => touchPositions.remove(event.pointer));

  @override
  Widget build(BuildContext context) {
    const radius = DebugTouchIndicatorLayer.indicatorDiameter / 2;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: track,
      onPointerMove: track,
      onPointerUp: forget,
      onPointerCancel: forget,
      child: Stack(
        textDirection: TextDirection.ltr,
        children: [
          widget.child,
          for (final position in touchPositions.values)
            Positioned(
              left: position.dx - radius,
              top: position.dy - radius,
              child: IgnorePointer(
                child: Container(
                  key: const ValueKey('debug-touch-indicator'),
                  width: DebugTouchIndicatorLayer.indicatorDiameter,
                  height: DebugTouchIndicatorLayer.indicatorDiameter,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: DkColors.accent.withValues(alpha: 0.35),
                    border: Border.all(color: DkColors.accent, width: 2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
