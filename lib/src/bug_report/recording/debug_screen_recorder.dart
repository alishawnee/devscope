import 'dart:async';

import 'package:devscope/src/bug_report/recording/debug_gif.dart';
import 'package:devscope/src/bug_report/recording/debug_recorded_picture.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// A finished recording.
@immutable
class DebugScreenRecording {
  const DebugScreenRecording({required this.gif, required this.duration});

  /// An animated GIF: every ticket system and chat plays one.
  final Uint8List gif;
  final Duration duration;

  /// `0:12, 1.4 MB`.
  String get summary {
    final kilobytes = gif.length / 1024;
    final size = kilobytes < 1000
        ? '${kilobytes.ceil()} KB'
        : '${(kilobytes / 1024).toStringAsFixed(1)} MB';
    return '${debugRecordingTime(duration)}, $size';
  }
}

/// `1:05`.
String debugRecordingTime(Duration duration) =>
    '${duration.inMinutes}:'
    '${'${duration.inSeconds % 60}'.padLeft(2, '0')}';

typedef DebugPictureCapture =
    Future<DebugRecordedPicture?> Function({
      ({int width, int height})? size,
      List<Offset> touches,
    });

/// Records what the app shows, with the taps, for a bug report: four
/// pictures a second, in Dart alone, so it asks for no permission and works
/// on every platform. Not while the panel is open or the app is in the
/// background.
///
/// Encoded as it goes, in an isolate, and kept in memory only: the last
/// recording, until another one starts, its report is shared and closed, or
/// [clear].
class DebugScreenRecorder extends ChangeNotifier {
  DebugScreenRecorder({
    this._capture = captureDebugRecordedPicture,
    this._encode = _encodeInIsolate,
  });

  static final DebugScreenRecorder instance = DebugScreenRecorder();

  static const Duration pictureInterval = Duration(milliseconds: 250);

  /// Recording ends here by itself, and the button then waits for a tap.
  static const Duration maxDuration = Duration(minutes: 1);

  /// It ends here too, so the report can still be sent.
  static const int maxBytes = 8 * 1024 * 1024;

  /// How long a tap stays in the picture: a quick one falls between two.
  static const int _touchPictures = 2;

  final DebugPictureCapture _capture;
  final Future<DebugGifFrame?> Function(DebugGifPixels pixels) _encode;

  static Future<DebugGifFrame?> _encodeInIsolate(DebugGifPixels pixels) =>
      compute(encodeDebugGifFrame, pixels);

  Timer? _timer;
  int _tickCount = 0;
  int _byteCount = 0;
  Future<void>? _pictureInProgress;
  Future<void>? _stopInProgress;

  /// Tells a picture still being encoded that its recording is over.
  int _recordingNumber = 0;
  bool _hasLoggedFailure = false;
  ({int width, int height})? _size;
  Uint8List? _lastPixels;
  final List<({DebugGifFrame frame, Duration at})> _frames = [];

  /// Each finger's place, with how many more pictures show it once lifted;
  /// null while it is down.
  final Map<int, ({Offset position, int? picturesLeft})> _touches = {};

  DebugScreenRecording? _recording;

  /// The finished recording; null while there is none.
  DebugScreenRecording? get recording => _recording;

  bool get isRecording => _timer != null;

  /// How much is recorded, the pauses left out.
  Duration get elapsed => pictureInterval * _tickCount;

  /// Whether the recording in progress takes no more pictures: it reached
  /// [maxDuration] or [maxBytes], and waits for [stop].
  bool get isFull => elapsed >= maxDuration || _byteCount >= maxBytes;

  /// Starts a recording, dropping the one before. A no-op when the kit is
  /// off, or `DevScopeConfig.capturesScreenshots` is.
  void start() {
    if (!DebugKit.isEnabled ||
        !DebugKitRuntime.config.capturesScreenshots ||
        isRecording) {
      return;
    }
    _forget();
    _hasLoggedFailure = false;
    _timer = Timer.periodic(pictureInterval, (_) => _tick());
    GestureBinding.instance.pointerRouter.addGlobalRoute(_followTouch);
    notifyListeners();
  }

  /// Ends the recording: [recording] has it, or is null when no picture
  /// could be taken.
  Future<void> stop() =>
      _stopInProgress ??= _stop().whenComplete(() => _stopInProgress = null);

  Future<void> _stop() async {
    if (!isRecording) return;
    final number = _recordingNumber;
    _timer?.cancel();
    await _pictureInProgress;
    // Cleared meanwhile.
    if (number != _recordingNumber) return;
    final end = elapsed;
    final size = _size;
    final frames = [..._frames];
    _endCapture();
    if (size != null && frames.isNotEmpty) {
      final start = frames.first.at;
      _recording = DebugScreenRecording(
        gif: buildDebugGif(
          width: size.width,
          height: size.height,
          frames: [
            for (final (:frame, :at) in frames) (frame: frame, at: at - start),
          ],
          // The last picture stays a second, before it all plays again.
          end: end - start + const Duration(seconds: 1),
        ),
        duration: end - start,
      );
    }
    notifyListeners();
  }

  /// Drops the recording, the one in progress too.
  void clear() {
    if (!isRecording && _recording == null) return;
    _forget();
    notifyListeners();
  }

  void _forget() {
    _endCapture();
    _recording = null;
  }

  void _endCapture() {
    _recordingNumber++;
    if (_timer != null) {
      _timer?.cancel();
      _timer = null;
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_followTouch);
    }
    _tickCount = 0;
    _byteCount = 0;
    _size = null;
    _lastPixels = null;
    _frames.clear();
    _touches.clear();
  }

  void _followTouch(PointerEvent event) {
    switch (event) {
      case PointerDownEvent() || PointerMoveEvent():
        _touches[event.pointer] = (
          position: event.position,
          picturesLeft: null,
        );
      case PointerUpEvent():
        _touches[event.pointer] = (
          position: event.position,
          picturesLeft: _touchPictures,
        );
      case PointerCancelEvent():
        _touches.remove(event.pointer);
      default:
        break;
    }
  }

  static bool get _isPaused =>
      DebugPanelState.isOpen.value ||
      DebugPanelOpener.isUnlocking.value ||
      !WidgetsBinding.instance.framesEnabled;

  void _tick() {
    if (_isPaused || isFull) {
      _touches.clear();
      return;
    }
    final secondsBefore = elapsed.inSeconds;
    _tickCount++;
    if (elapsed.inSeconds != secondsBefore) notifyListeners();
    // A slow phone takes fewer pictures, at their right times.
    if (_pictureInProgress != null) return;
    _pictureInProgress = _takePicture().whenComplete(
      () => _pictureInProgress = null,
    );
  }

  Future<void> _takePicture() async {
    final number = _recordingNumber;
    final at = elapsed;
    final touches = [for (final touch in _touches.values) touch.position];
    _touches.updateAll(
      (_, touch) => (
        position: touch.position,
        picturesLeft: switch (touch.picturesLeft) {
          null => null,
          final left => left - 1,
        },
      ),
    );
    _touches.removeWhere((_, touch) => (touch.picturesLeft ?? 1) <= 0);
    try {
      final picture = await _capture(size: _size, touches: touches);
      if (picture == null || number != _recordingNumber) return;
      final (:pixels, :width, :height) = picture;
      final frame = await _encode((
        pixels: pixels,
        previous: _lastPixels,
        width: width,
        height: height,
      ));
      if (number != _recordingNumber) return;
      _size = (width: width, height: height);
      _lastPixels = pixels;
      if (frame == null) return;
      _frames.add((frame: frame, at: at));
      _byteCount += frame.byteCount;
      if (_byteCount >= maxBytes) notifyListeners();
    } catch (error, stackTrace) {
      if (_hasLoggedFailure) return;
      _hasLoggedFailure = true;
      DebugKitRuntime.talker.warning(
        'Bug report: a picture of the recording could not be taken',
        error,
        stackTrace,
      );
    }
  }
}
