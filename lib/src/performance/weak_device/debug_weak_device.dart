import 'dart:math' as math;

import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// Runs the app as an old phone would: each frame takes [slowdown] times as
/// long to prepare, and images get little memory. In memory only.
///
/// The slowdown is real work time, not slower animations: a frame that no
/// longer fits its budget is dropped, as on such a phone. It covers what
/// Flutter does in a frame (animations, build, layout, paint), not the GPU's
/// drawing, nor the app's code between two frames.
class DebugWeakDevice extends ChangeNotifier {
  DebugWeakDevice();

  static final DebugWeakDevice instance = DebugWeakDevice();

  /// The slowdowns offered; 1 is the device's own speed.
  static const List<int> slowdownChoices = [1, 2, 4, 6];

  /// The image cache while [hasLittleImageMemory]; Flutter's own is 100 MB.
  static const int littleImageMemoryBytes = 25 << 20;

  /// The most added to one frame, so that a very slow one never makes the
  /// system think that the app hangs.
  static const Duration maxAddedTime = Duration(seconds: 1);

  final Stopwatch _frameTime = Stopwatch();
  int _slowdown = 1;
  int? _frameCallbackId;
  _FrameSlower? _frameSlower;
  int? _ownImageMemoryBytes;
  Duration _lastAddedTime = Duration.zero;

  int get slowdown => _slowdown;
  bool get hasLittleImageMemory => _ownImageMemoryBytes != null;
  bool get isActive => _slowdown > 1 || hasLittleImageMemory;

  /// What was added to the last frame.
  @visibleForTesting
  Duration get lastAddedTime => _lastAddedTime;

  void setSlowdown(int slowdown) {
    if (slowdown == _slowdown) return;
    _slowdown = slowdown;
    if (slowdown > 1) {
      _start();
    } else {
      _stop();
    }
    notifyListeners();
  }

  void setLittleImageMemory(bool isLittle) {
    if (isLittle == hasLittleImageMemory) return;
    final imageCache = PaintingBinding.instance.imageCache;
    final ownBytes = _ownImageMemoryBytes;
    if (ownBytes == null) {
      _ownImageMemoryBytes = imageCache.maximumSizeBytes;
      imageCache.maximumSizeBytes = math.min(
        imageCache.maximumSizeBytes,
        littleImageMemoryBytes,
      );
    } else {
      // Unless the app has set another size meanwhile.
      if (imageCache.maximumSizeBytes ==
          math.min(ownBytes, littleImageMemoryBytes)) {
        imageCache.maximumSizeBytes = ownBytes;
      }
      _ownImageMemoryBytes = null;
    }
    notifyListeners();
  }

  void reset() {
    setSlowdown(1);
    setLittleImageMemory(false);
  }

  void _start() {
    if (_frameSlower != null) return;
    final frameSlower = _frameSlower = _FrameSlower(_slowFrame);
    RendererBinding.instance.rootPipelineOwner.adoptChild(frameSlower);
    _followNextFrame(isRescheduling: false);
  }

  void _stop() {
    if (_frameCallbackId case final id?) {
      SchedulerBinding.instance.cancelFrameCallbackWithId(id);
    }
    _frameCallbackId = null;
    if (_frameSlower case final frameSlower?) {
      RendererBinding.instance.rootPipelineOwner.dropChild(frameSlower);
      frameSlower.dispose();
    }
    _frameSlower = null;
    _frameTime
      ..stop()
      ..reset();
  }

  /// Notes when the next frame begins, asking for none itself.
  void _followNextFrame({required bool isRescheduling}) {
    _frameCallbackId = SchedulerBinding.instance.scheduleFrameCallback(
      (_) {
        _frameTime
          ..reset()
          ..start();
        _followNextFrame(isRescheduling: true);
      },
      rescheduling: isRescheduling,
      scheduleNewFrame: false,
    );
  }

  /// Keeps the frame, painted but not yet sent, for the time a slower device
  /// would still need.
  void _slowFrame() {
    if (!_frameTime.isRunning) return;
    _lastAddedTime = Duration.zero;
    // The panel stays quick.
    if (!DebugPanelState.isOpen.value) {
      final worked = _frameTime.elapsed;
      final added = worked * (_slowdown - 1);
      _lastAddedTime = added > maxAddedTime ? maxAddedTime : added;
      final end = worked + _lastAddedTime;
      // Nothing else runs meanwhile, as when the app itself is busy.
      while (_frameTime.elapsed < end) {}
    }
    _frameTime.stop();
  }
}

/// Comes after the app's own pipelines, once they have painted and before
/// the frame is sent to be drawn: a frame counts as prepared once sent.
base class _FrameSlower extends PipelineOwner {
  _FrameSlower(this.onPainted) : super(onSemanticsUpdate: (_) {});

  final VoidCallback onPainted;

  @override
  void flushPaint() {
    super.flushPaint();
    onPainted();
  }
}
