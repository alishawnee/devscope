/// How long one frame took to build (UI thread) and to draw (raster
/// thread).
class DebugFrameSample {
  const DebugFrameSample({
    required this.finishedAt,
    required this.buildDuration,
    required this.rasterDuration,
    this.screen,
    this.slowdown = 1,
  });

  final DateTime finishedAt;
  final Duration buildDuration;
  final Duration rasterDuration;

  /// The app screen the frame was built for, masked; null when the app gives
  /// no `DevScopeConfig.currentRouteLocation`.
  final String? screen;

  /// How much slower the app was made to run then (`DebugWeakDevice`); 1 is
  /// the device's own speed.
  final int slowdown;

  /// The longer of the two.
  Duration get longest =>
      buildDuration > rasterDuration ? buildDuration : rasterDuration;

  /// A frame is slow when either thread went over [frameBudget].
  bool isSlowFor(Duration frameBudget) =>
      buildDuration > frameBudget || rasterDuration > frameBudget;
}
