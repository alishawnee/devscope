import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// The repaint boundary around the whole app, which the bug report
/// screenshots: set by `DebugAppRestartScope` when the app has one, else by
/// `DebugUiOverridesScope` (`devScopeBuilder`).
final GlobalKey debugAppScreenshotBoundaryKey = GlobalKey(
  debugLabel: 'debugAppScreenshotBoundary',
);

/// Puts [child] under the repaint boundary the bug report screenshots
/// ([debugAppScreenshotBoundaryKey]), unless a boundary above already holds
/// the key: the outermost one wins.
class DebugAppScreenshotBoundary extends StatelessWidget {
  const DebugAppScreenshotBoundary({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.getInheritedWidgetOfExactType<_ScreenshotBoundaryMarker>() !=
        null) {
      return child;
    }
    return _ScreenshotBoundaryMarker(
      child: RepaintBoundary(key: debugAppScreenshotBoundaryKey, child: child),
    );
  }
}

class _ScreenshotBoundaryMarker extends InheritedWidget {
  const _ScreenshotBoundaryMarker({required super.child});

  @override
  bool updateShouldNotify(_ScreenshotBoundaryMarker oldWidget) => false;
}

/// The screen captures stay below this pixel ratio, so a report stays small.
const double _maxScreenshotPixelRatio = 2;

/// What the app shows under [boundaryKey], or null when there is no
/// boundary (tests, or the panel disabled). The caller owns the image and
/// disposes it. It is not encoded here: that waits until a report is shared.
Future<ui.Image?> captureDebugAppScreenshot({
  GlobalKey? boundaryKey,
  double devicePixelRatio = _maxScreenshotPixelRatio,
}) async {
  final renderObject = (boundaryKey ?? debugAppScreenshotBoundaryKey)
      .currentContext
      ?.findRenderObject();
  if (renderObject is! RenderRepaintBoundary) return null;
  // Flutter refuses an unpainted boundary, in debug builds only: elsewhere
  // `debugNeedsPaint` itself throws, and a QA build would never capture.
  var needsPaint = false;
  assert(() {
    needsPaint = renderObject.debugNeedsPaint;
    return true;
  }());
  if (needsPaint) await SchedulerBinding.instance.endOfFrame;
  return renderObject.toImage(
    pixelRatio: math.min(devicePixelRatio, _maxScreenshotPixelRatio),
  );
}
