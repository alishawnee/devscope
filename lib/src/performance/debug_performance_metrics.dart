import 'dart:ui' show FramePhase;

import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/performance/debug_frame_sample.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device.dart';
import 'package:devscope/src/shared/debug_ring_buffer.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Frame timings and startup time for the debug Performance screen.
///
/// `DevScope.configure` calls [start] (and `DevScope.reset` calls
/// [stop]). From then on Flutter hands over the frame timings in batches (a
/// cheap callback); the last [recentFrameCapacity] frames and the last
/// [slowFrameCapacity] slow ones are kept, in memory.
class DebugPerformanceMetrics extends ChangeNotifier {
  DebugPerformanceMetrics({
    this._clock = DateTime.now,
    this._currentScreen = _shownScreen,
    this._currentSlowdown = _weakDeviceSlowdown,
  });

  static final DebugPerformanceMetrics instance = DebugPerformanceMetrics();

  static const int recentFrameCapacity = 120;
  static const int slowFrameCapacity = 200;

  /// The budget of one frame at 60 Hz.
  static const Duration frameBudget = Duration(microseconds: 16667);

  /// The screen of the panel's own frames, which are not kept: they say
  /// nothing about the app.
  static const String panelScreen = 'the debug panel';

  static String? _shownScreen() => DebugPanelState.isOpen.value
      ? panelScreen
      : DebugCurrentRoute.read(reportsFailure: false);

  static int _weakDeviceSlowdown() => DebugWeakDevice.instance.slowdown;

  final DateTime Function() _clock;
  final String? Function() _currentScreen;
  final int Function() _currentSlowdown;

  /// The screens shown lately, each with the first frame it was shown in and
  /// how much slower the app was made to run.
  final DebugRingBuffer<({int frameNumber, String? screen, int slowdown})>
  _screens = DebugRingBuffer(60);
  final DebugRingBuffer<DebugFrameSample> _recentFrames = DebugRingBuffer(
    recentFrameCapacity,
  );
  final DebugRingBuffer<DebugFrameSample> _slowFrames = DebugRingBuffer(
    slowFrameCapacity,
  );

  DateTime? _mainStartedAt;
  Duration? _timeToFirstFrame;
  int _frameCount = 0;
  int _slowFrameCount = 0;
  bool _isStarted = false;
  bool _isFollowingScreens = false;

  /// From the first [start] (`DevScope.configure`, meant to run first in
  /// `main`) to the first frame on screen.
  Duration? get timeToFirstFrame => _timeToFirstFrame;
  int get frameCount => _frameCount;
  int get slowFrameCount => _slowFrameCount;

  /// Newest first.
  List<DebugFrameSample> get slowFrames => _slowFrames.newestFirst;

  /// The [slowFrames] by screen, the one with the most first. A screen is its
  /// path without the query, its ids as `{id}`: `/orders/1` and `/orders/2`
  /// are one. The frames of a simulated weak device are apart.
  List<({String screen, int slowdown, int count, Duration worst})>
  get slowScreens {
    final byScreen =
        <
          (String, int),
          ({String screen, int slowdown, int count, Duration worst})
        >{};
    for (final frame in slowFrames) {
      final location = frame.screen;
      if (location == null) continue;
      final screen = DevMockImportPaths.generalize(
        location.split(RegExp('[?#]')).first,
      );
      final key = (screen, frame.slowdown);
      final known = byScreen[key];
      final worst = known?.worst ?? Duration.zero;
      byScreen[key] = (
        screen: screen,
        slowdown: frame.slowdown,
        count: (known?.count ?? 0) + 1,
        worst: frame.longest > worst ? frame.longest : worst,
      );
    }
    return byScreen.values.toList()..sort((a, b) {
      final byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : b.worst.compareTo(a.worst);
    });
  }

  /// The mean build and raster times of the recent frames.
  ({Duration build, Duration raster})? get recentAverages {
    final frames = _recentFrames.items;
    if (frames.isEmpty) return null;
    var buildMicroseconds = 0;
    var rasterMicroseconds = 0;
    for (final frame in frames) {
      buildMicroseconds += frame.buildDuration.inMicroseconds;
      rasterMicroseconds += frame.rasterDuration.inMicroseconds;
    }
    return (
      build: Duration(microseconds: buildMicroseconds ~/ frames.length),
      raster: Duration(microseconds: rasterMicroseconds ~/ frames.length),
    );
  }

  /// Starts collecting. Safe to call more than once.
  void start() {
    if (_isStarted) return;
    _isStarted = true;
    SchedulerBinding.instance.addTimingsCallback(recordTimings);
    // Timings come up to a second after their frame, when another screen may
    // be shown: the screen is noted in the frame itself. This callback asks
    // for no frame, and cannot be removed.
    if (!_isFollowingScreens) {
      _isFollowingScreens = true;
      SchedulerBinding.instance.addPersistentFrameCallback((_) {
        if (!_isStarted) return;
        noteScreen(
          _currentScreen(),
          frameNumber: SchedulerBinding
              .instance
              .platformDispatcher
              .frameData
              .frameNumber,
          slowdown: _currentSlowdown(),
        );
      });
    }
    // The startup time is measured once, from the first start only.
    if (_mainStartedAt != null) return;
    final mainStartedAt = _mainStartedAt = _clock();
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
      _timeToFirstFrame = _clock().difference(mainStartedAt);
      notifyListeners();
    });
  }

  /// Stops collecting frame timings; what was collected is kept.
  void stop() {
    if (!_isStarted) return;
    _isStarted = false;
    SchedulerBinding.instance.removeTimingsCallback(recordTimings);
  }

  /// Whether the frame timings are followed now.
  @visibleForTesting
  bool get isStarted => _isStarted;

  /// Keeps [screen] as the one shown from the frame [frameNumber] on, with
  /// the app running [slowdown] times slower.
  @visibleForTesting
  void noteScreen(
    String? screen, {
    required int frameNumber,
    int slowdown = 1,
  }) {
    final last = _screens.items.lastOrNull;
    if (last != null && last.screen == screen && last.slowdown == slowdown) {
      return;
    }
    _screens.add((
      frameNumber: frameNumber,
      screen: screen,
      slowdown: slowdown,
    ));
  }

  /// What was noted for the frame [frameNumber]; the last one where the
  /// platform numbers no frame (the web).
  ({int frameNumber, String? screen, int slowdown})? _shownIn(
    int frameNumber,
  ) => frameNumber < 0
      ? _screens.items.lastOrNull
      : _screens.items
            .where((shown) => shown.frameNumber <= frameNumber)
            .lastOrNull;

  /// When [timing]'s frame was done, by the device's clock; now where the
  /// platform does not say.
  DateTime _finishedAt(FrameTiming timing) {
    final wallTime = timing.timestampInMicroseconds(
      FramePhase.rasterFinishWallTime,
    );
    return wallTime > 0
        ? DateTime.fromMicrosecondsSinceEpoch(wallTime)
        : _clock();
  }

  /// Adds a batch of frame timings; [SchedulerBinding] calls it.
  @visibleForTesting
  void recordTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      final shown = _shownIn(timing.frameNumber);
      recordFrame(
        DebugFrameSample(
          finishedAt: _finishedAt(timing),
          buildDuration: timing.buildDuration,
          rasterDuration: timing.rasterDuration,
          screen: shown?.screen,
          slowdown: shown?.slowdown ?? 1,
        ),
      );
    }
    notifyListeners();
  }

  @visibleForTesting
  void recordFrame(DebugFrameSample frame) {
    if (frame.screen == panelScreen) return;
    _frameCount++;
    _recentFrames.add(frame);
    if (frame.isSlowFor(frameBudget)) {
      _slowFrameCount++;
      _slowFrames.add(frame);
    }
  }

  void clearSlowFrames() {
    _slowFrames.clear();
    _slowFrameCount = 0;
    notifyListeners();
  }
}
