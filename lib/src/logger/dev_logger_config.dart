import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/logger/dev_console_sink.dart';
import 'package:devscope/src/logger/dev_log_colors.dart';
import 'package:devscope/src/logger/dev_log_level.dart';
import 'package:devscope/src/logger/dev_log_sink.dart';
import 'package:devscope/src/logger/dev_logger.dart';
import 'package:devscope/src/logger/dev_panel_sink.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

/// How `DevLogger` filters, masks and sends its records; set it with
/// `DevLogger.configure` or `DevScopeConfig.logger`.
///
/// ```dart
/// DevLogger.configure(
///   DevLoggerConfig(
///     levels: {'network': DevLogLevel.info},
///     disabledTags: {'analytics'},
///     sinks: [
///       const DevPanelSink(),
///       DevCallbackSink(
///         (record) => crashReporter.log(record.toString()),
///         minLevel: DevLogLevel.warning,
///         runsInRelease: true,
///       ),
///     ],
///   ),
/// );
/// ```
///
/// Tags are matched with the tags below them: `network` also matches
/// `network.http`, not `networking`.
class DevLoggerConfig {
  /// A configuration; every setting is optional.
  ///
  /// [maxRecordsPerSecond], when set, must be above 0.
  const DevLoggerConfig({
    this._minLevel,
    this.levels = const {},
    this.enabledTags = const {},
    this.disabledTags = const {},
    this._sinks,
    this.redactor = SensitiveDataRedactor.standard,
    this.dedupeWindow,
    this.maxRecordsPerSecond,
    this.includeCallerTag = false,
    this.colors = DevLogColors.standard,
  }) : assert((maxRecordsPerSecond ?? 1) > 0);

  final DevLogLevel? _minLevel;
  final List<DevLogSink>? _sinks;

  /// The least important level logged by a tag that [levels] does not name.
  ///
  /// When not given: [defaultMinLevel].
  DevLogLevel get minLevel => _minLevel ?? defaultMinLevel;

  /// [DevLogLevel.debug] in debug builds, and [DevLogLevel.warning] in
  /// release and profile builds.
  static DevLogLevel get defaultMinLevel =>
      DevLogger.isReleaseMode ? DevLogLevel.warning : DevLogLevel.debug;

  /// The least important level logged by a tag and the tags below it,
  /// instead of [minLevel]: `{'network': DevLogLevel.info}`. The longest
  /// matching tag wins: `network.http` over `network`.
  final Map<String, DevLogLevel> levels;

  /// When not empty, only these tags (and the tags below them) are logged.
  /// `DevLogger.root`, whose tag is empty, is then left out.
  final Set<String> enabledTags;

  /// Tags (and the tags below them) never logged, whatever [enabledTags]
  /// and [levels] say.
  final Set<String> disabledTags;

  /// Where the records go; [defaultSinks] when not given.
  ///
  /// In release and profile builds only the sinks with
  /// [DevLogSink.runsInRelease] true get records; with none, every log call
  /// returns at once.
  ///
  /// A list given here replaces [defaultSinks]. To keep the Logs tool and
  /// still print in a debug build without the panel
  /// (`--dart-define=DEBUG_KIT=false`, where a [DevPanelSink] writes
  /// nothing), add
  /// `DebugKit.isEnabled ? const DevPanelSink() : const DevConsoleSink()`.
  List<DevLogSink> get sinks => _sinks ?? defaultSinks;

  /// Masks every record before any sink gets it: its message, error, stack
  /// trace, fields, tag and caller. [SensitiveDataRedactor.standard] by
  /// default, which adds the app's rules (`DevScopeConfig.redaction`).
  ///
  /// `DevScope.configure` sets those rules only in debug builds. In
  /// release, call `SensitiveDataRedactor.configureAppRules` yourself, or
  /// pass a redactor with your field names.
  final SensitiveDataRedactor redactor;

  /// When set, a record identical to one sent less than this long ago
  /// (same tag, level and masked message) is not sent; their count is sent
  /// later, as one record with `DevLogRecord.repeats`, once the window has
  /// passed and another record is logged, or on `DevLogger.flush()`. Off
  /// (null) by default.
  ///
  /// A record logged with an error or a stack trace is never held back, so
  /// distinct failures with the same message are all sent. The fields of
  /// the records held back are not kept: the count record carries none.
  final Duration? dedupeWindow;

  /// When set, at most this many records below [DevLogLevel.error] are
  /// sent each second; the rest are dropped and counted, and the count is
  /// sent once, as a warning tagged `dev_logger`, when the next second's
  /// first record is logged or on `DevLogger.flush()`. Unlimited (null) by
  /// default.
  ///
  /// Errors and critical records are never limited nor counted. Without
  /// [dedupeWindow], a dropped record is not built nor masked.
  final int? maxRecordsPerSecond;

  /// Whether each record names the line that logged it
  /// (`DevLogRecord.caller`). It reads the current stack trace on every
  /// record sent, which costs time: off by default.
  ///
  /// The caller is the first frame outside the logger that names a
  /// `package:` or `file:` location; it is null when none does, as in a
  /// build with `--obfuscate` or `--split-debug-info`, whose frames are
  /// bare addresses.
  final bool includeCallerTag;

  /// The colors of the lines in the Logs tool (`DevPanelSink`) and the
  /// console (`DevConsoleSink`, and the kit's Talker): by level, by tag and
  /// by Talker key. [DevLogColors.standard] by default.
  ///
  /// ```dart
  /// colors: DevLogColors(
  ///   tags: {'payments': DevLogColor.green},
  ///   levels: {DevLogLevel.info: DevLogColor.teal},
  /// ),
  /// ```
  final DevLogColors colors;

  /// The sinks used when [sinks] is not given: a [DevPanelSink] when the
  /// panel is compiled in ([DebugKit.isEnabled]), whose Talker also prints
  /// to the console; a [DevConsoleSink] otherwise. Neither runs in release
  /// builds.
  static List<DevLogSink> get defaultSinks =>
      DebugKit.isEnabled ? const [DevPanelSink()] : const [DevConsoleSink()];
}
