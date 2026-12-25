import 'dart:math';

/// Reads and writes the durations of mock files: `300ms`, `1.5s`, `2m`,
/// `1h`, `1d`, or a bare number of milliseconds.
abstract final class DevMockDurations {
  static final RegExp _pattern = RegExp(
    r'^\s*(\d+(?:\.\d+)?)\s*(ms|s|m|h|d)?\s*$',
  );

  /// The longest duration read: a million days. `now` moved further would
  /// leave the dates Dart can hold.
  static const int _maxMicros = 1000000 * Duration.microsecondsPerDay;

  /// [value] as a [Duration], or null when it is not one of the accepted
  /// forms, is negative, or is over a million days.
  static Duration? tryParse(Object? value) {
    if (value is num) {
      return _ofMicros(value * Duration.microsecondsPerMillisecond.toDouble());
    }
    if (value is! String) return null;
    final match = _pattern.firstMatch(value);
    if (match == null) return null;
    final amount = double.parse(match.group(1)!);
    final unitMicros = switch (match.group(2)) {
      null || 'ms' => Duration.microsecondsPerMillisecond,
      's' => Duration.microsecondsPerSecond,
      'm' => Duration.microsecondsPerMinute,
      'h' => Duration.microsecondsPerHour,
      _ => Duration.microsecondsPerDay,
    };
    return _ofMicros(amount * unitMicros);
  }

  /// Null for NaN and infinity too (`.nan` and `.inf` in YAML).
  static Duration? _ofMicros(double micros) =>
      micros >= 0 && micros <= _maxMicros
      ? Duration(microseconds: micros.round())
      : null;

  /// [duration] in the shortest exact form: `1d`, `2h`, `5m`, `3s`, `250ms`.
  static String format(Duration duration) {
    final micros = duration.inMicroseconds;
    for (final (unit, size) in const [
      ('d', Duration.microsecondsPerDay),
      ('h', Duration.microsecondsPerHour),
      ('m', Duration.microsecondsPerMinute),
      ('s', Duration.microsecondsPerSecond),
    ]) {
      if (micros != 0 && micros % size == 0) return '${micros ~/ size}$unit';
    }
    if (micros % Duration.microsecondsPerMillisecond == 0) {
      return '${duration.inMilliseconds}ms';
    }
    return '${micros / Duration.microsecondsPerMillisecond}ms';
  }
}

/// How long a mocked response waits before it is answered: fixed, or random
/// between [min] and [max].
///
/// Written as `delay: 300ms` or `delay: {min: 100ms, max: 800ms}`.
final class DevMockDelay {
  /// A delay of exactly [duration].
  const DevMockDelay.fixed(Duration duration) : min = duration, max = duration;

  /// A delay picked evenly between [min] and [max], both included.
  const DevMockDelay.range(this.min, this.max);

  /// No delay.
  static const DevMockDelay zero = DevMockDelay.fixed(Duration.zero);

  /// The shortest delay.
  final Duration min;

  /// The longest delay; equal to [min] for a fixed delay.
  final Duration max;

  /// Whether the delay is always the same.
  bool get isFixed => min == max;

  /// A delay from this range, using [random].
  Duration sample(Random random) {
    if (isFixed) return min;
    final span = max.inMicroseconds - min.inMicroseconds;
    // nextInt takes at most 2^32; a coarser step keeps long ranges uniform.
    const limit = 1 << 32;
    if (span < limit) {
      return Duration(
        microseconds: min.inMicroseconds + random.nextInt(span + 1),
      );
    }
    return Duration(
      microseconds: min.inMicroseconds + (random.nextDouble() * span).round(),
    );
  }

  /// The delay as written in YAML: `300ms`, or `{min: …, max: …}`.
  Object toJson() => isFixed
      ? DevMockDurations.format(min)
      : {
          'min': DevMockDurations.format(min),
          'max': DevMockDurations.format(max),
        };

  @override
  bool operator ==(Object other) =>
      other is DevMockDelay && other.min == min && other.max == max;

  @override
  int get hashCode => Object.hash(min, max);

  @override
  String toString() => 'DevMockDelay(${toJson()})';
}
