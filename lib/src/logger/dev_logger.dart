import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/logger/dev_log_level.dart';
import 'package:devscope/src/logger/dev_log_record.dart';
import 'package:devscope/src/logger/dev_log_sink.dart';
import 'package:devscope/src/logger/dev_logger_config.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:flutter/foundation.dart';
// Prefixed: Flutter's foundation exports `internal` only in recent
// versions, and the floor is 3.44.
import 'package:meta/meta.dart' as meta;
import 'package:talker_flutter/talker_flutter.dart' show AnsiPen;

/// The kit's logger: tagged, filtered by level and tag, and masked before
/// any output sees a record.
///
/// ```dart
/// const log = DevLogger('payments');
///
/// log.info('Card added', fields: {'cardNumber': number, 'amount': 25});
/// log.error('Payment failed', error: error, stackTrace: stackTrace);
/// log.debug(() => 'Cart: ${cart.describe()}'); // built only when logged
/// ```
///
/// It works without `DevScope.configure`, and costs nothing until it is
/// used. By default a debug build sends records from
/// [DevLogLevel.debug] up to the panel's Logs tool (`DevPanelSink`), and a
/// release or profile build sends nothing: there, only the sinks an app
/// opts in with `DevLogSink.runsInRelease` get records, and with none every
/// call returns at once. Change this with [configure].
///
/// Every record is masked before any sink gets it: its tag, message,
/// error, stack trace and fields go through `DevLoggerConfig.redactor`, and
/// long texts keep only their masked start. See `DevLogRecord`.
///
/// Logging never throws: a message function or a sink that fails is caught
/// and, in debug builds, reported once with `debugPrint`.
///
/// A log call made while a record is being built or sent is ignored, so
/// nothing can loop: one made by a sink's `write`, but also one made by a
/// message function, a field's `toJson()` or `toString()`, or an error's
/// `toString()`. Such a call is dropped without a note. A [configure] call
/// made then (from a sink) takes effect once the record is sent.
///
/// The configuration is per isolate, like every static. A background
/// isolate (`compute`, `Isolate.run`) starts with the defaults, so in a
/// release build its records go nowhere unless that isolate calls
/// [configure] too.
class DevLogger {
  /// A logger whose records carry [tag] (`payments`). Dots make a tree of
  /// tags: settings for `payments` also apply to `payments.card`.
  const DevLogger(this.tag);

  /// The logger without a tag.
  static const DevLogger root = DevLogger('');

  /// The tag of this logger's records; empty for [root].
  final String tag;

  /// A logger tagged [name] below this one: `payments.card` for
  /// `DevLogger('payments').child('card')`.
  DevLogger child(String name) => DevLogger(tag.isEmpty ? name : '$tag.$name');

  /// Whether a record of [level] from this logger would be sent now: use it
  /// before preparing costly fields.
  bool isEnabledFor(DevLogLevel level) => _pipeline.accepts(level, tag);

  /// Logs [message] at [level].
  ///
  /// [message] is any object, logged by its `toString()`; a function
  /// (`() => 'text'`) is called only when the record is sent, so a
  /// filtered call costs nothing. [error] and [stackTrace] are logged with
  /// it; an `Error` logged without a stack trace brings its own. [fields]
  /// are logged as JSON, masked by name and by value.
  void log(
    DevLogLevel level,
    Object message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  }) {
    final pipeline = _pipeline;
    if (!pipeline.accepts(level, tag)) return;
    pipeline.write(level, tag, message, error, stackTrace, fields);
  }

  /// Logs [message] at [DevLogLevel.verbose]; see [log].
  void verbose(
    Object message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  }) {
    log(
      DevLogLevel.verbose,
      message,
      error: error,
      stackTrace: stackTrace,
      fields: fields,
    );
  }

  /// Logs [message] at [DevLogLevel.debug]; see [log].
  void debug(
    Object message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  }) {
    log(
      DevLogLevel.debug,
      message,
      error: error,
      stackTrace: stackTrace,
      fields: fields,
    );
  }

  /// Logs [message] at [DevLogLevel.info]; see [log].
  void info(
    Object message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  }) {
    log(
      DevLogLevel.info,
      message,
      error: error,
      stackTrace: stackTrace,
      fields: fields,
    );
  }

  /// Logs [message] at [DevLogLevel.warning]; see [log].
  void warning(
    Object message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  }) {
    log(
      DevLogLevel.warning,
      message,
      error: error,
      stackTrace: stackTrace,
      fields: fields,
    );
  }

  /// Logs [message] at [DevLogLevel.error]; see [log].
  void error(
    Object message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  }) {
    log(
      DevLogLevel.error,
      message,
      error: error,
      stackTrace: stackTrace,
      fields: fields,
    );
  }

  /// Logs [message] at [DevLogLevel.critical]; see [log].
  void critical(
    Object message, {
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  }) {
    log(
      DevLogLevel.critical,
      message,
      error: error,
      stackTrace: stackTrace,
      fields: fields,
    );
  }

  /// The configuration set by [configure], or the defaults
  /// (`const DevLoggerConfig()`).
  static DevLoggerConfig get config => _pipeline.config;

  /// Sets how every logger filters, masks and sends its records, in every
  /// build. Records the previous configuration still held (repeat and
  /// drop counts) are sent first.
  ///
  /// `DevScopeConfig.logger` calls it from `DevScope.configure`. Since
  /// an app usually configures the kit in debug builds only, call it
  /// yourself for a configuration that must hold in release builds too.
  ///
  /// Called while a record is sent (from a sink), it takes effect once
  /// that record is sent to every sink; [config] stays the previous one
  /// until then. It applies to the current isolate only.
  static void configure(DevLoggerConfig config) {
    if (_pipeline.isSending) {
      _deferredConfig = config;
      return;
    }
    _pipeline.sendPending(_now());
    _pipeline = _DevLogPipeline(config);
    applyTalkerKeyColors();
  }

  /// Gives the kit's Talker the console pens of [config]'s colors
  /// (`DevLogColors.talkerKeyPens`: the recolored levels and HTTP tags, and
  /// `DevLogColors.talkerKeys`), so its console prints them in those colors.
  /// Does nothing before `DevScope.configure` or with the panel off.
  ///
  /// Talker keeps its key colors in one map shared by every Talker, so the
  /// pens replaced by the last call are put back first: colors set back to
  /// the standard ones, or [reset], leave Talker's own pens.
  @meta.internal
  static void applyTalkerKeyColors() {
    _restoreTalkerPens();
    if (!DebugKit.isEnabled) return;
    final talker = DebugKitRuntime.configuredTalker;
    if (talker == null) return;
    final pens = config.colors.talkerKeyPens;
    if (pens.isEmpty) return;
    final talkerPens = talker.settings.colors;
    for (final entry in pens.entries) {
      _replacedTalkerPens[entry.key] = talkerPens[entry.key];
      talkerPens[entry.key] = entry.value;
    }
    _recoloredTalkerPens = talkerPens;
  }

  /// The pens [applyTalkerKeyColors] replaced, by Talker key (null for a
  /// key Talker had no pen for), and the map it replaced them in.
  static final Map<String, AnsiPen?> _replacedTalkerPens = {};
  static Map<String, AnsiPen>? _recoloredTalkerPens;

  /// Puts back the pens [applyTalkerKeyColors] replaced.
  static void _restoreTalkerPens() {
    final talkerPens = _recoloredTalkerPens;
    if (talkerPens != null) {
      for (final entry in _replacedTalkerPens.entries) {
        final originalPen = entry.value;
        if (originalPen == null) {
          talkerPens.remove(entry.key);
        } else {
          talkerPens[entry.key] = originalPen;
        }
      }
    }
    _replacedTalkerPens.clear();
    _recoloredTalkerPens = null;
  }

  /// Sends the repeat and drop counts held back, then flushes every sink
  /// that runs in this build (`DevLogSink.flush`); for example before the
  /// app goes to the background.
  static Future<void> flush() => _pipeline.flush(_now());

  /// Whether the logger runs as in a release build: true in release and
  /// profile builds, where only the sinks with `DevLogSink.runsInRelease`
  /// get records and `DevLoggerConfig.defaultMinLevel` is a warning.
  static bool get isReleaseMode => !kDebugMode || (isReleaseOverride ?? false);

  /// Set to true to run as in a release build; for tests. It can only turn
  /// release mode on, never off.
  @visibleForTesting
  static bool? isReleaseOverride;

  /// The clock the records are timed with, instead of `DateTime.now`; for
  /// tests of `DevLoggerConfig.dedupeWindow` and
  /// `DevLoggerConfig.maxRecordsPerSecond`.
  @visibleForTesting
  static DateTime Function()? clockOverride;

  /// Back to the default configuration, with no repeat or drop count held
  /// and the sequence back at 0; for tests (`DevScope.reset` calls it).
  /// Leaves [isReleaseOverride] and [clockOverride] as they are.
  ///
  /// `@internal` rather than `@visibleForTesting`, because
  /// `DevScope.reset` calls it from another library of the package.
  @meta.internal
  static void reset() {
    _restoreTalkerPens();
    _pipeline = _DevLogPipeline(const DevLoggerConfig());
    _deferredConfig = null;
    _sequence = 0;
  }

  static _DevLogPipeline _pipeline = _DevLogPipeline(const DevLoggerConfig());

  /// The sequence number of the last record sent.
  static int _sequence = 0;

  /// What [configure] got while a record was sent; set once it is sent.
  static DevLoggerConfig? _deferredConfig;

  /// Sets the configuration [configure] deferred, if any.
  static void _configureDeferred() {
    final config = _deferredConfig;
    if (config == null) return;
    _deferredConfig = null;
    configure(config);
  }

  /// The line of [stackTrace] that logged: its first frame outside the
  /// logger that names a `package:` or `file:` location, such as
  /// `package:app/payments/card_screen.dart:42:7`. Null when no frame
  /// does, as in a build with `--obfuscate` or `--split-debug-info`.
  ///
  /// What `DevLoggerConfig.includeCallerTag` reads, open for tests.
  @visibleForTesting
  static String? callerIn(StackTrace stackTrace) =>
      _DevLogPipeline.callerIn(stackTrace);

  static DateTime _now() => (clockOverride ?? DateTime.now)();
}

/// What a tag is allowed: whether it is logged, and from which level when
/// `DevLoggerConfig.levels` names it.
final class _TagRule {
  const _TagRule(this.level, {this.isEnabled = true});

  static const _TagRule enabled = _TagRule(null);
  static const _TagRule disabled = _TagRule(null, isEnabled: false);

  /// The tag's own level; null for `DevLoggerConfig.minLevel`.
  final DevLogLevel? level;
  final bool isEnabled;
}

/// Identical records held back by `DevLoggerConfig.dedupeWindow`.
///
/// Equal to another when its level, tag and message are: it is its own key
/// in the set of repeats, so the message is kept once.
class _Repeat {
  _Repeat(this.level, this.tag, this.message, this.since);

  final DevLogLevel level;
  final String tag;
  final String message;

  @override
  late final int hashCode = Object.hash(level, tag, message.length, message);

  @override
  bool operator ==(Object other) =>
      other is _Repeat &&
      other.level == level &&
      other.message.length == message.length &&
      other.tag == tag &&
      other.message == message;

  /// When the first of them was sent.
  final DateTime since;

  /// How many were held back since.
  int count = 0;
}

/// One configuration at work: its sinks for each kind of build, the rules
/// it worked out for each tag, and its repeat and rate counters.
class _DevLogPipeline {
  _DevLogPipeline(this.config)
    : _debugSinks = List.unmodifiable(config.sinks),
      _releaseSinks = _releaseSinksOf(config.sinks),
      _levels = Map.of(config.levels),
      _enabledTags = Set.of(config.enabledTags),
      _disabledTags = Set.of(config.disabledTags);

  final DevLoggerConfig config;
  final List<DevLogSink> _debugSinks;
  final List<DevLogSink> _releaseSinks;
  final Map<String, DevLogLevel> _levels;
  final Set<String> _enabledTags;
  final Set<String> _disabledTags;

  late final DevLogLevel? _debugLowestLevel = _lowestLevel(_debugSinks);
  late final DevLogLevel? _releaseLowestLevel = _lowestLevel(_releaseSinks);

  /// Rules worked out so far, by tag; emptied when it grows past
  /// [_maxCachedTags] (tags built from data).
  final Map<String, _TagRule> _rules = {};
  static const int _maxCachedTags = 512;

  final Set<_Repeat> _repeats = {};
  static const int _maxTrackedRepeats = 64;

  DateTime? _rateWindowStart;
  int _rateCount = 0;
  int _droppedCount = 0;
  static const Duration _oneSecond = Duration(seconds: 1);

  /// The tag of the record that reports dropped records.
  static const String _droppedTag = 'dev_logger';

  final Set<DevLogSink> _failedSinks = Set.identity();

  /// Whether a record is being built or sent: a log call made then (by a
  /// sink, a message function, a `toString()`) is ignored.
  bool _isSending = false;

  /// Whether a record is being built or sent now.
  bool get isSending => _isSending;

  static final RegExp _framePattern = RegExp(r'\((.+)\)\s*$');
  static const String _loggerPath = 'devscope/src/logger/';

  List<DevLogSink> get _sinks =>
      DevLogger.isReleaseMode ? _releaseSinks : _debugSinks;

  DevLogLevel? get _sinksLowestLevel =>
      DevLogger.isReleaseMode ? _releaseLowestLevel : _debugLowestLevel;

  /// Whether a record of [level] tagged [tag] goes to at least one sink.
  bool accepts(DevLogLevel level, String tag) {
    final lowest = _sinksLowestLevel;
    if (lowest == null || !level.isAtLeast(lowest)) return false;
    final rule = _ruleFor(tag);
    if (!rule.isEnabled) return false;
    return level.isAtLeast(rule.level ?? config.minLevel);
  }

  /// Masks the record, holds it back when it repeats or is over the rate,
  /// and sends it to the sinks.
  void write(
    DevLogLevel level,
    String tag,
    Object message,
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  ) {
    if (_isSending) return;
    _isSending = true;
    try {
      _write(level, tag, message, error, stackTrace, fields);
    } catch (failure) {
      _reportDroppedRecord(failure);
    } finally {
      _isSending = false;
    }
    DevLogger._configureDeferred();
  }

  /// Sends the repeat and drop counts held back.
  void sendPending(DateTime now) {
    if (_isSending) return;
    _isSending = true;
    try {
      final repeats = List.of(_repeats);
      _repeats.clear();
      for (final repeat in repeats) {
        _sendRepeat(repeat, now);
      }
      _sendDropped(now);
    } finally {
      _isSending = false;
    }
    DevLogger._configureDeferred();
  }

  Future<void> flush(DateTime now) async {
    sendPending(now);
    for (final sink in _sinks) {
      try {
        await sink.flush();
      } catch (error) {
        _reportFailure(sink, error);
      }
    }
  }

  void _write(
    DevLogLevel level,
    String tag,
    Object message,
    Object? error,
    StackTrace? stackTrace,
    Map<String, Object?>? fields,
  ) {
    final now = DevLogger._now();
    // Errors are never rate-limited: they are what a release sink is for.
    final isRateLimited = !level.isAtLeast(DevLogLevel.error);
    final dedupes = config.dedupeWindow != null;
    // Without dedupe, the rate is checked before any masking work.
    if (!dedupes && isRateLimited && !_isWithinRate(now)) return;
    final redactor = config.redactor;
    final maskedTag = redactor.truncateAndMask(tag);
    final maskedMessage = redactor.truncateAndMask(_evaluate(message));
    // A record with an error or a stack trace is never collapsed: each
    // failure is kept.
    final hasFailure = error != null || stackTrace != null;
    if (dedupes && !hasFailure) {
      if (_isRepeat(level, maskedTag, maskedMessage, now)) return;
    }
    if (dedupes && isRateLimited && !_isWithinRate(now)) return;
    final errorText = error == null ? null : _textOf(error);
    final trace = stackTrace ?? (error is Error ? error.stackTrace : null);
    final caller = config.includeCallerTag ? _caller() : null;
    final record = DevLogRecord(
      time: now,
      level: level,
      tag: maskedTag,
      maskedMessage: maskedMessage,
      maskedError: _maskOrNull(redactor, errorText),
      errorType: error?.runtimeType.toString(),
      maskedStackTrace: _maskOrNull(redactor, trace?.toString()),
      maskedFields: _maskedFields(redactor, fields),
      sequence: ++DevLogger._sequence,
      caller: _maskOrNull(redactor, caller),
    );
    _send(record);
  }

  void _send(DevLogRecord record) {
    for (final sink in _sinks) {
      if (!record.level.isAtLeast(sink.minLevel)) continue;
      try {
        sink.write(record);
      } catch (error) {
        _reportFailure(sink, error);
      }
    }
  }

  /// Says once, in debug builds, that [sink] failed; by type only, since
  /// the error's text could hold what was logged.
  void _reportFailure(DevLogSink sink, Object error) {
    if (!kDebugMode || !_failedSinks.add(sink)) return;
    final type = sink.runtimeType;
    debugPrint('DevLogger: $type threw ${error.runtimeType}; not shown again.');
  }

  /// Says, in debug builds, that a record could not be masked or sent.
  static void _reportDroppedRecord(Object failure) {
    if (!kDebugMode) return;
    debugPrint('DevLogger: a record was dropped (${failure.runtimeType}).');
  }

  _TagRule _ruleFor(String tag) {
    final cached = _rules[tag];
    if (cached != null) return cached;
    if (_rules.length >= _maxCachedTags) _rules.clear();
    return _rules[tag] = _ruleOf(tag);
  }

  _TagRule _ruleOf(String tag) {
    if (_disabledTags.any((pattern) => _matches(tag, pattern))) {
      return _TagRule.disabled;
    }
    final isListed = _enabledTags.any((pattern) => _matches(tag, pattern));
    if (_enabledTags.isNotEmpty && !isListed) return _TagRule.disabled;
    String? longest;
    for (final pattern in _levels.keys) {
      if (!_matches(tag, pattern)) continue;
      if (longest == null || pattern.length > longest.length) longest = pattern;
    }
    if (longest == null) return _TagRule.enabled;
    return _TagRule(_levels[longest]);
  }

  /// Whether [tag] is [pattern] or a tag below it.
  static bool _matches(String tag, String pattern) =>
      tag == pattern || tag.startsWith('$pattern.');

  /// Whether the record repeats one sent less than
  /// `DevLoggerConfig.dedupeWindow` ago: it is then counted, not sent.
  bool _isRepeat(DevLogLevel level, String tag, String message, DateTime now) {
    final window = config.dedupeWindow;
    if (window == null) return false;
    _sendExpiredRepeats(now, window);
    final candidate = _Repeat(level, tag, message, now);
    final repeat = _repeats.lookup(candidate);
    if (repeat != null) {
      repeat.count++;
      return true;
    }
    if (_repeats.length >= _maxTrackedRepeats) {
      final repeats = List.of(_repeats);
      _repeats.clear();
      for (final repeat in repeats) {
        _sendRepeat(repeat, now);
      }
    }
    _repeats.add(candidate);
    return false;
  }

  void _sendExpiredRepeats(DateTime now, Duration window) {
    final expired = [
      for (final repeat in _repeats)
        if (now.difference(repeat.since) >= window) repeat,
    ];
    for (final repeat in expired) {
      _repeats.remove(repeat);
      _sendRepeat(repeat, now);
    }
  }

  void _sendRepeat(_Repeat repeat, DateTime now) {
    if (repeat.count == 0) return;
    final record = DevLogRecord(
      time: now,
      level: repeat.level,
      tag: repeat.tag,
      maskedMessage: repeat.message,
      sequence: ++DevLogger._sequence,
      repeats: repeat.count,
    );
    _send(record);
  }

  /// Whether the record fits in this second's `maxRecordsPerSecond`; it
  /// is counted as dropped otherwise.
  bool _isWithinRate(DateTime now) {
    final max = config.maxRecordsPerSecond;
    if (max == null) return true;
    final start = _rateWindowStart;
    if (start == null || now.difference(start) >= _oneSecond) {
      _sendDropped(now);
      _rateWindowStart = now;
      _rateCount = 0;
    }
    if (_rateCount >= max) {
      _droppedCount++;
      return false;
    }
    _rateCount++;
    return true;
  }

  void _sendDropped(DateTime now) {
    if (_droppedCount == 0) return;
    final max = config.maxRecordsPerSecond;
    final message = '$_droppedCount log records dropped: over $max per second';
    _droppedCount = 0;
    final record = DevLogRecord(
      time: now,
      level: DevLogLevel.warning,
      tag: _droppedTag,
      maskedMessage: message,
      sequence: ++DevLogger._sequence,
    );
    _send(record);
  }

  /// The first frame of the current stack outside the logger:
  /// `package:app/payments/card_screen.dart:42:7`.
  static String? _caller() => callerIn(StackTrace.current);

  /// The first frame of [stackTrace] outside the logger that names a
  /// `package:` or `file:` location; null when none does.
  static String? callerIn(StackTrace stackTrace) {
    final frames = stackTrace.toString().split('\n');
    for (final frame in frames) {
      if (frame.contains(_loggerPath)) continue;
      if (!frame.contains('package:') && !frame.contains('file:')) continue;
      final location = _framePattern.firstMatch(frame)?.group(1);
      return location ?? frame.trim();
    }
    return null;
  }

  static List<DevLogSink> _releaseSinksOf(List<DevLogSink> sinks) =>
      List.unmodifiable(sinks.where((sink) => sink.runsInRelease));

  static DevLogLevel? _lowestLevel(List<DevLogSink> sinks) {
    DevLogLevel? lowest;
    for (final sink in sinks) {
      final level = sink.minLevel;
      if (lowest == null || !level.isAtLeast(lowest)) lowest = level;
    }
    return lowest;
  }

  /// [message], or what it returns when it is a function, as text.
  static String _evaluate(Object message) {
    try {
      final value = message is Object? Function() ? message() : message;
      return '$value';
    } catch (error) {
      return '(log message failed: ${error.runtimeType})';
    }
  }

  static String _textOf(Object value) {
    try {
      return value.toString();
    } catch (_) {
      return '(${value.runtimeType}.toString failed)';
    }
  }

  static String? _maskOrNull(SensitiveDataRedactor redactor, String? text) =>
      text == null ? null : redactor.truncateAndMask(text);

  static Map<String, Object?> _maskedFields(
    SensitiveDataRedactor redactor,
    Map<String, Object?>? fields,
  ) {
    if (fields == null || fields.isEmpty) return const {};
    try {
      final masked = redactor.redactValue(fields);
      if (masked is Map<String, Object?>) return masked;
    } catch (error) {
      const key = SensitiveDataRedactor.truncatedFieldsKey;
      return {key: '(fields not logged: ${error.runtimeType})'};
    }
    return const {};
  }
}
