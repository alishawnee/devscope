import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:devscope/src/shared/debug_screen_capture.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// One picture of a recording: RGBA rows.
typedef DebugRecordedPicture = ({Uint8List pixels, int width, int height});

/// The longest side of a recorded picture: a phone's screen near its size in
/// points, where every text still reads.
const double _longestSide = 800;

/// The radius of the circle drawn under a finger, in the app's points.
const double _touchRadius = 22;

/// Whether the app has the boundary that is recorded: `devScopeBuilder` or
/// a `DebugAppRestartScope`.
bool get canRecordDebugApp =>
    debugAppScreenshotBoundaryKey.currentContext != null;

/// What the app shows now, with a circle under each of [touches] (global
/// positions); null when it cannot be captured now. Of [size] when given
/// (every picture of a recording is as large as its first one), the app
/// centered in it.
Future<DebugRecordedPicture?> captureDebugRecordedPicture({
  ({int width, int height})? size,
  List<Offset> touches = const [],
}) async {
  final binding = WidgetsBinding.instance;
  // A picture is taken of a painted screen, not of one about to change.
  if (binding.hasScheduledFrame) await binding.endOfFrame;
  final boundary = debugAppScreenshotBoundaryKey.currentContext
      ?.findRenderObject();
  if (boundary is! RenderRepaintBoundary ||
      !boundary.hasSize ||
      boundary.size.isEmpty) {
    return null;
  }
  final appSize = boundary.size;
  final ownScale = math.min(1.0, _longestSide / appSize.longestSide);
  final width = size?.width ?? math.max(1, (appSize.width * ownScale).round());
  final height =
      size?.height ?? math.max(1, (appSize.height * ownScale).round());
  final scale = math.min(width / appSize.width, height / appSize.height);
  final corner = Offset(
    (width - appSize.width * scale) / 2,
    (height - appSize.height * scale) / 2,
  );
  final touchCenters = [
    for (final touch in touches) boundary.globalToLocal(touch) * scale + corner,
  ];

  final appImage = await boundary.toImage(pixelRatio: scale);
  final pictureRecorder = ui.PictureRecorder();
  final canvas = Canvas(pictureRecorder)
    ..drawColor(const Color(0xFF000000), BlendMode.src)
    ..drawImage(appImage, corner, Paint());
  for (final center in touchCenters) {
    canvas
      ..drawCircle(
        center,
        _touchRadius * scale,
        Paint()..color = const Color(0x59EF4444),
      )
      ..drawCircle(
        center,
        _touchRadius * scale,
        Paint()
          ..color = const Color(0xFFEF4444)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
  }
  final picture = pictureRecorder.endRecording();
  ui.Image? image;
  try {
    image = await picture.toImage(width, height);
    final bytes = await image.toByteData();
    if (bytes == null) return null;
    return (pixels: Uint8List.sublistView(bytes), width: width, height: height);
  } finally {
    image?.dispose();
    picture.dispose();
    appImage.dispose();
  }
}
