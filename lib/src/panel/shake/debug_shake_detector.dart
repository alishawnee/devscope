import 'dart:async';
import 'dart:math' as math;

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:sensors_plus/sensors_plus.dart';

/// Calls [onShake] when the device is shaken: [requiredPeaks] jolts
/// stronger than [threshold] within [window], then waits [cooldown] before
/// it can fire again (so one shake opens the panel once).
///
/// A jolt counts once, when the reading rises past [threshold] or swings
/// the other way: a reading that stays high in one direction (a sensor
/// still settling, a phone in a moving car) is one jolt, never a shake.
/// Readings in the first [warmUp] after [start] or [restartWarmUp] (the app
/// coming back to the foreground) are ignored, as the motion sensor reports
/// spikes while it settles. While
/// [isPaused] (the panel is open) nothing counts, and [restartCooldown]
/// (called when the panel closes) waits [cooldown] again, so going back
/// from the panel never reopens it.
///
/// It reads the accelerometer without gravity
/// (`userAccelerometerEventStream`), so holding or tilting the phone never
/// counts. Neither Android nor iOS asks the user for permission.
class DebugShakeDetector {
  DebugShakeDetector({
    required this.onShake,
    this._events,
    this.threshold = defaultThreshold,
    this.requiredPeaks = defaultRequiredPeaks,
    this.window = const Duration(milliseconds: 800),
    this.cooldown = const Duration(seconds: 2),
    this.warmUp = const Duration(seconds: 1),
    bool Function()? isPaused,
    this._clock = DateTime.now,
  }) : _isPaused = isPaused ?? _neverPaused;

  static bool _neverPaused() => false;

  /// m/s² without gravity; a firm shake, not a walk or a tap on the table.
  static const double defaultThreshold = 15;
  static const int defaultRequiredPeaks = 2;

  final void Function() onShake;
  final double threshold;
  final int requiredPeaks;
  final Duration window;
  final Duration cooldown;
  final Duration warmUp;
  final bool Function() _isPaused;
  final Stream<UserAccelerometerEvent>? _events;
  final DateTime Function() _clock;

  StreamSubscription<UserAccelerometerEvent>? _subscription;
  final List<DateTime> _peakTimes = [];
  DateTime? _lastShakeAt;
  DateTime? _ignoreUntil;

  /// The reading that began the jolt going on now, until a reading below
  /// [threshold]; null between jolts.
  UserAccelerometerEvent? _joltStart;

  bool get isListening => _subscription != null;

  /// The zone [start] was called in. [onShake] runs there, outside the
  /// guarded zone that watches the sensor, so its failures (an async one
  /// included) reach the app's own error handling instead of stopping
  /// detection for the rest of the session.
  Zone _callerZone = Zone.root;

  void start() {
    if (_subscription != null) return;
    _callerZone = Zone.current;
    restartWarmUp();
    // A platform without the sensor plugin (tests, desktop) or a device
    // without an accelerometer (a simulator) fails, some of it outside the
    // stream: the detector then stops, saying why at debug level.
    runZonedGuarded(() {
      final events =
          _events ??
          userAccelerometerEventStream(
            samplingPeriod: SensorInterval.uiInterval,
          );
      _subscription = events.listen(
        handleEvent,
        onError: _stopAfterSensorError,
        cancelOnError: true,
      );
    }, _stopAfterSensorError);
  }

  void _stopAfterSensorError(Object error, StackTrace stackTrace) {
    DebugKitRuntime.talker.debug(
      'Shake: the motion sensor failed; shaking no longer opens the panel',
      error,
      stackTrace,
    );
    stop();
  }

  void stop() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _peakTimes.clear();
    _joltStart = null;
  }

  /// Ignores the readings of the next [warmUp], while the sensor settles:
  /// called on start and when the app comes back to the foreground.
  void restartWarmUp() {
    _ignoreUntil = _clock().add(warmUp);
    _peakTimes.clear();
    _joltStart = null;
  }

  /// Waits [cooldown] from now before a shake can fire again, forgetting
  /// the jolts so far. Called when the panel closes.
  void restartCooldown() {
    _lastShakeAt = _clock();
    _peakTimes.clear();
  }

  void handleEvent(UserAccelerometerEvent event) {
    final strength = math.sqrt(
      event.x * event.x + event.y * event.y + event.z * event.z,
    );
    if (strength < threshold) {
      _joltStart = null;
      return;
    }
    // Still the same jolt (it counted when it began), unless the reading
    // swung the other way, as a fast shake does between two samples.
    final joltStart = _joltStart;
    if (joltStart != null && !_isOpposite(joltStart, event)) return;
    _joltStart = event;
    final now = _clock();
    final ignoreUntil = _ignoreUntil;
    if (ignoreUntil != null && now.isBefore(ignoreUntil)) return;
    if (_isPaused()) {
      _peakTimes.clear();
      return;
    }
    final lastShakeAt = _lastShakeAt;
    if (lastShakeAt != null && now.difference(lastShakeAt) < cooldown) return;
    _peakTimes
      ..removeWhere((peakTime) => now.difference(peakTime) > window)
      ..add(now);
    if (_peakTimes.length < requiredPeaks) return;
    _peakTimes.clear();
    _lastShakeAt = now;
    try {
      _callerZone.run(onShake);
    } catch (error, stackTrace) {
      // One failed shake must not stop the next ones.
      _callerZone.handleUncaughtError(error, stackTrace);
    }
  }

  static bool _isOpposite(
    UserAccelerometerEvent first,
    UserAccelerometerEvent second,
  ) => first.x * second.x + first.y * second.y + first.z * second.z < 0;
}
