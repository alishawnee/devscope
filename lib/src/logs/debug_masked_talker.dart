import 'dart:async';

import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// A Talker that holds [source]'s lines masked, for the Logs tool: Talker's
/// screen and its copy and share actions then only see masked text.
///
/// It is seeded from [source]'s history and follows its stream until
/// [dispose]. [source] and its history are not changed, except that
/// [cleanHistory] cleans both, as Talker's own Clean history action did.
///
/// Seeding masks nothing: each line is masked when it is first shown,
/// searched, copied or shared ([DebugMaskedTalkerData]), so opening the
/// Logs tool costs the same whatever the history holds.
class DebugMaskedTalker extends Talker {
  factory DebugMaskedTalker(
    Talker source, {
    SensitiveDataRedactor redactor = SensitiveDataRedactor.standard,
  }) {
    final settings = TalkerSettings(
      useConsoleLogs: false,
      maxHistoryItems: source.settings.maxHistoryItems,
      timeFormat: source.settings.timeFormat,
    );
    return DebugMaskedTalker._(source, redactor, settings);
  }

  DebugMaskedTalker._(this.source, this._redactor, TalkerSettings settings)
    : super(
        settings: settings,
        // Written straight to the history: Talker's own logCustom builds
        // each line's text, which would mask the whole history now.
        history: DefaultTalkerHistory(
          settings,
          history: [
            for (final data in source.history)
              DebugMaskedTalkerData(data, _redactor),
          ],
        ),
      ) {
    _subscription = source.stream.listen(
      (data) => logCustom(DebugMaskedTalkerData(data, _redactor)),
    );
  }

  /// The Talker whose lines are shown.
  final Talker source;

  final SensitiveDataRedactor _redactor;
  late final StreamSubscription<TalkerData> _subscription;

  /// Stops following [source]; call it when the screen closes.
  Future<void> dispose() => _subscription.cancel();

  @override
  void cleanHistory() {
    source.cleanHistory();
    super.cleanHistory();
  }
}

/// [original] with its message, error and exception text, and the full text
/// that copy and share use, masked. Keeps its key, level, title and time.
///
/// Each text is masked the first time it is read, then kept; a text over
/// [SensitiveDataRedactor.maxTextChars] keeps only its masked start
/// ([SensitiveDataRedactor.truncateAndMask]), as a network body does.
class DebugMaskedTalkerData extends TalkerLog {
  DebugMaskedTalkerData(this._original, this._redactor)
    : super(
        null,
        key: _original.key,
        title: _original.title,
        stackTrace: _maskedStackTrace(_original.stackTrace, _redactor),
        time: _original.time,
        pen: _original.pen,
        logLevel: _original.logLevel,
      );

  final TalkerData _original;
  final SensitiveDataRedactor _redactor;

  /// A stack trace the app built from text could carry data: masked too.
  static StackTrace? _maskedStackTrace(
    StackTrace? stackTrace,
    SensitiveDataRedactor redactor,
  ) {
    if (stackTrace == null) return null;
    return StackTrace.fromString(redactor.truncateAndMask('$stackTrace'));
  }

  final Map<TimeFormat, String> _textByTimeFormat = {};

  late final String? _message = _maskedText(_original.message);

  late final Exception? _exception = _maskedException(_original.exception);

  late final Error? _error = _maskedError(_original.error);

  @override
  String? get message => _message;

  @override
  Object? get exception => _exception;

  @override
  Error? get error => _error;

  /// The original's own text (a custom log, such as an HTTP log, builds it
  /// from more than its message), masked.
  @override
  String generateTextMessage({
    TimeFormat timeFormat = TimeFormat.timeAndSeconds,
  }) {
    final cached = _textByTimeFormat[timeFormat];
    if (cached != null) return cached;
    final text = _original.generateTextMessage(timeFormat: timeFormat);
    return _textByTimeFormat[timeFormat] = _redactor.truncateAndMask(text);
  }

  String? _maskedText(String? text) =>
      text == null ? null : _redactor.truncateAndMask(text);

  Exception? _maskedException(Object? exception) {
    if (exception == null) return null;
    final text = _redactor.truncateAndMask(exception.toString());
    return _MaskedException(text, exception.runtimeType);
  }

  Error? _maskedError(Error? error) {
    if (error == null) return null;
    final text = _redactor.truncateAndMask(error.toString());
    return _MaskedError(text, error.runtimeType);
  }
}

/// An exception shown by its masked text, under its original type's name.
class _MaskedException implements Exception {
  const _MaskedException(this._text, this._type);

  final String _text;
  final Type _type;

  @override
  Type get runtimeType => _type;

  @override
  String toString() => _text;
}

/// An error shown by its masked text, under its original type's name.
class _MaskedError extends Error {
  _MaskedError(this._text, this._type);

  final String _text;
  final Type _type;

  @override
  Type get runtimeType => _type;

  @override
  String toString() => _text;
}
