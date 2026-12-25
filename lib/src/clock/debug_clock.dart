import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter/foundation.dart';

/// The app's time, which the Clock tool can move: to see a session, an offer
/// or a code expire without waiting, or without changing the phone's clock.
///
/// Read the time with [DebugClock.now] instead of `DateTime.now()`, and set
/// `DevScopeConfig.usesDebugClock` to show the tool. Only what reads
/// [now] moves: the server, other packages, timers and the kit's own logs
/// stay on the real time.
///
/// Held in memory: closing the app goes back to the real time, a restart in
/// place (`DebugAppRestart`) does not. It notifies its listeners when it is
/// moved.
class DebugClock extends ChangeNotifier {
  /// A clock of its own, for a test or a screen given its own; the app reads
  /// [now]. [readRealTime] is `DateTime.now` unless a test gives its own.
  DebugClock({this._readRealTime = DateTime.now});

  /// The clock [now] reads.
  static final DebugClock instance = DebugClock();

  /// The app's time: the real one, moved by [offset]. Safe to call in every
  /// build: a release build always gets `DateTime.now()`, and so does an app
  /// that hides the tool (`DevScopeConfig.hiddenModuleIds`).
  static DateTime now() {
    if (!DebugKit.isEnabled) return DateTime.now();
    if (!instance.isMoved ||
        !DebugKitRuntime.isEnabled ||
        DebugKitRuntime.isHidden(DebugBuiltInModuleIds.clock)) {
      return DateTime.now();
    }
    return instance.current;
  }

  /// How far the clock moves at most: a hundred years.
  static const Duration maxOffset = Duration(days: 36525);

  final DateTime Function() _readRealTime;
  Duration _offset = Duration.zero;

  /// How far the clock is from the real time: ahead, or behind when
  /// negative.
  Duration get offset => _offset;

  /// Whether the clock shows another time than the real one.
  bool get isMoved => _offset != Duration.zero;

  /// The time this clock shows; it goes on from there.
  DateTime get current => _readRealTime().add(_offset);

  /// Moves the clock by [duration], forward or (negative) back, from where it
  /// is now. Throws an [ArgumentError] past [maxOffset].
  void moveBy(Duration duration) => _setOffset(_offset + duration);

  /// Moves the clock to [time]. Throws an [ArgumentError] past [maxOffset].
  void moveTo(DateTime time) => _setOffset(time.difference(_readRealTime()));

  /// Back to the real time.
  void reset() => _setOffset(Duration.zero);

  void _setOffset(Duration offset) {
    if (!DebugKit.isEnabled || offset == _offset) return;
    if (offset.abs() > maxOffset) {
      throw ArgumentError.value(offset, 'offset', 'is over $maxOffset');
    }
    _offset = offset;
    DebugTimeline.instance.record(
      DebugTimelineEventKind.lifecycle,
      isMoved
          ? 'Clock moved: ${debugClockOffsetLabel(offset)}'
          : 'Clock back to the real time',
    );
    notifyListeners();
  }
}

/// [offset] in words: `3 d ahead`, `1 h 30 min behind`.
String debugClockOffsetLabel(Duration offset) {
  if (offset == Duration.zero) return 'real time';
  final direction = offset.isNegative ? 'behind' : 'ahead';
  final minutes = (offset.inSeconds.abs() / 60).round();
  if (minutes == 0) return 'under a minute $direction';
  final days = minutes ~/ Duration.minutesPerDay;
  final hours = minutes % Duration.minutesPerDay ~/ Duration.minutesPerHour;
  final minutesLeft = minutes % Duration.minutesPerHour;
  return [
    if (days > 0) '$days d',
    if (hours > 0) '$hours h',
    if (minutesLeft > 0) '$minutesLeft min',
    direction,
  ].join(' ');
}
