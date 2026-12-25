import 'package:devscope/src/logger/dev_log_colors.dart';
import 'package:devscope/src/logger/dev_log_record.dart';
import 'package:devscope/src/logger/dev_log_sink.dart';
import 'package:devscope/src/logger/dev_logger.dart';
import 'package:flutter/foundation.dart';

/// A sink that prints each masked record with `debugPrint`:
/// `[INFO] 12:04:31.250 payments: Card added {"last4":"****1234"}`.
///
/// It is the default sink of a debug build whose panel is off
/// (`--dart-define=DEBUG_KIT=false`); with the panel on, the panel's
/// Talker prints the records itself (see `DevPanelSink`). Add one to
/// `DevLoggerConfig.sinks` to print in any case. It prints in release
/// builds only with [runsInRelease] true.
class DevConsoleSink extends DevLogSink {
  /// A console sink from [minLevel] up.
  ///
  /// [usesColors] colours the level label with ANSI codes; by default they
  /// are on, except on iOS, macOS and the web, whose consoles show the
  /// codes as text. [colors] are the label's colors; by default the
  /// logger's (`DevLoggerConfig.colors`). [prettyFields] prints the fields as
  /// indented JSON, one per line. Lines longer than [maxLineLength] are
  /// wrapped, so Android's logcat, which cuts lines at about 1,000 characters,
  /// keeps them whole.
  const DevConsoleSink({
    super.minLevel,
    super.runsInRelease,
    this.usesColors,
    this.colors,
    this.prettyFields = false,
    this.maxLineLength = 800,
  }) : assert(maxLineLength > 0);

  /// Whether the level label is coloured; null for the platform's default.
  final bool? usesColors;

  /// The label's colors: by level, by tag; `DevLoggerConfig.colors` when
  /// null.
  final DevLogColors? colors;

  /// Whether the fields are printed as indented JSON.
  final bool prettyFields;

  /// The longest line printed; longer lines are wrapped.
  final int maxLineLength;

  static const String _reset = '\x1B[0m';

  @override
  void write(DevLogRecord record) {
    final label = _label(record);
    final time = _time(record.time);
    final text = record.toText(prettyFields: prettyFields);
    debugPrint('$label $time $text', wrapWidth: maxLineLength);
  }

  String _label(DevLogRecord record) {
    final label = '[${record.level.name.toUpperCase()}]';
    if (!(usesColors ?? _platformShowsColors)) return label;
    final color = (colors ?? DevLogger.config.colors).colorOf(record).ansi;
    return '$color$label$_reset';
  }

  static bool get _platformShowsColors {
    if (kIsWeb) return false;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => false,
      _ => true,
    };
  }

  static String _time(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    final millis = time.millisecond.toString().padLeft(3, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}.$millis';
  }
}
