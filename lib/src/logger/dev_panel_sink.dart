import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/logger/dev_log_colors.dart';
import 'package:devscope/src/logger/dev_log_level.dart';
import 'package:devscope/src/logger/dev_log_record.dart';
import 'package:devscope/src/logger/dev_log_sink.dart';
import 'package:devscope/src/logger/dev_logger.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// A sink that writes each masked record to the kit's Talker
/// (`DevScope.talker`), so it shows in the panel's Logs tool, and its
/// errors in the Errors tool.
///
/// The record's tag is the line's title (the message does not repeat it),
/// and its level the Talker level
/// and key (`info`, `error`…), so the Logs tool's level filters and colours
/// work. An HTTP tag (`DevHttpLogTags`) takes Talker's HTTP key, and a tag
/// that `DevLoggerConfig.colors` colors the key `dev.tag.<tag>`, so the line
/// takes that color in the Logs tool and in the Talker's console. The Talker
/// prints the line to the console too, unless it was built with
/// `useConsoleLogs: false`.
///
/// It is a default sink. It does nothing when the panel is off
/// ([DebugKit.isEnabled] false) and never runs in release builds:
/// [runsInRelease] is always false.
class DevPanelSink extends DevLogSink {
  /// A panel sink from [minLevel] up.
  const DevPanelSink({super.minLevel});

  /// Always false: the panel is compiled out of release builds.
  @override
  bool get runsInRelease => false;

  @override
  void write(DevLogRecord record) {
    if (!DebugKit.isEnabled) return;
    DebugKitRuntime.talker.logCustom(
      _DevPanelTalkerLog(record, DevLogger.config.colors),
    );
  }
}

/// [_record] as a Talker line titled by its tag.
class _DevPanelTalkerLog extends TalkerLog {
  _DevPanelTalkerLog(this._record, DevLogColors colors)
    : super(
        _record.toText(includesStackTrace: false, includesTag: false),
        key: _talkerKey(_record, colors),
        logLevel: _talkerLevel(_record.level),
        stackTrace: _record.toStackTrace(),
        time: _record.time,
        pen: _pen(_record, colors),
      );

  final DevLogRecord _record;

  @override
  String? get title =>
      DevLogColors.httpTalkerKeys[_record.tag] ??
      (_record.tag.isEmpty ? _record.level.name : _record.tag);

  /// Talker sets the title from the key; the tag stays the title.
  @override
  set title(String? value) {}

  /// The HTTP key for an HTTP tag, `dev.tag.<tag>` for a tag [colors]
  /// colors, else the level's key.
  static String _talkerKey(DevLogRecord record, DevLogColors colors) {
    final httpKey = DevLogColors.httpTalkerKeys[record.tag];
    if (httpKey != null) return httpKey;
    final tag = colors.coloringTag(record);
    if (tag != null) return '${DevLogColors.tagKeyPrefix}$tag';
    return DevLogColors.levelTalkerKey(record.level);
  }

  /// The console pen: null (the Talker's own pen for the key) while the
  /// line keeps its standard color.
  static AnsiPen? _pen(DevLogRecord record, DevLogColors colors) {
    final color = colors.colorOf(record);
    final keepsStandard =
        colors.coloringTag(record) == null &&
        color == DevLogColors.standard.colorOf(record);
    return keepsStandard ? null : color.pen;
  }

  static LogLevel _talkerLevel(DevLogLevel level) => switch (level) {
    DevLogLevel.verbose => LogLevel.verbose,
    DevLogLevel.debug => LogLevel.debug,
    DevLogLevel.info => LogLevel.info,
    DevLogLevel.warning => LogLevel.warning,
    DevLogLevel.error => LogLevel.error,
    DevLogLevel.critical => LogLevel.critical,
  };
}
