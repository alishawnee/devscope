import 'dart:ui' as ui;

/// What the app showed when the debug panel was opened: the screen and the
/// route. The bug report attaches it and the Navigation tool shows its
/// route. In memory only, the latest one.
class DebugPanelSnapshot {
  DebugPanelSnapshot({
    required this.capturedAt,
    required this.routeLocation,
    this.screenshot,
  });

  final DateTime capturedAt;

  /// The route's location, masked.
  final String routeLocation;

  /// The screen, not yet encoded. Owned by the snapshot.
  final ui.Image? screenshot;

  static DebugPanelSnapshot? _latest;

  /// Taken each time the bug button opens the panel.
  static DebugPanelSnapshot? get latest => _latest;

  /// Keeps [snapshot] as the latest and frees the previous screenshot.
  static void keepLatest(DebugPanelSnapshot snapshot) {
    final previousScreenshot = _latest?.screenshot;
    _latest = snapshot;
    if (!identical(previousScreenshot, snapshot.screenshot)) {
      previousScreenshot?.dispose();
    }
  }

  /// Frees the latest screenshot and keeps the rest of the snapshot; called
  /// when the panel closes, so the screen is not kept in memory after it.
  static void releaseScreenshot() {
    final latest = _latest;
    final screenshot = latest?.screenshot;
    if (latest == null || screenshot == null) return;
    _latest = DebugPanelSnapshot(
      capturedAt: latest.capturedAt,
      routeLocation: latest.routeLocation,
    );
    screenshot.dispose();
  }

  /// Drops the latest snapshot and frees its screenshot; for
  /// `DevScope.reset`.
  static void reset() {
    _latest?.screenshot?.dispose();
    _latest = null;
  }
}
