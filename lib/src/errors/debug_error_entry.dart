import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// One error of the debug error list, masked: an uncaught error (Flutter
/// or platform), or an error or critical line logged through `Logger`.
class DebugErrorEntry {
  const DebugErrorEntry({
    required this.kind,
    required this.message,
    required this.time,
    this.exceptionText,
    this.stackTraceText,
  });

  final String kind;
  final String message;
  final DateTime time;
  final String? exceptionText;
  final String? stackTraceText;

  /// The errors in [history], newest first. Failed HTTP calls are left out:
  /// the network inspector lists them.
  ///
  /// [cache] keeps each line's entry, so a live list masks a line once, not
  /// again on every new log line; use one cache per [redactor].
  static List<DebugErrorEntry> fromHistory(
    List<TalkerData> history, {
    SensitiveDataRedactor redactor = SensitiveDataRedactor.standard,
    Expando<DebugErrorEntry>? cache,
  }) {
    final entries = <DebugErrorEntry>[];
    for (final data in history.reversed) {
      final kind = kindOf(data);
      if (kind == null) continue;
      final entry = cache?[data] ?? _masked(data, kind, redactor);
      cache?[data] = entry;
      entries.add(entry);
    }
    return entries;
  }

  static DebugErrorEntry _masked(
    TalkerData data,
    String kind,
    SensitiveDataRedactor redactor,
  ) {
    String? masked(Object? value) =>
        value == null ? null : redactor.truncateAndMask('$value');
    return DebugErrorEntry(
      kind: kind,
      message: redactor.truncateAndMask(
        data.message ?? data.exception?.toString() ?? '(no message)',
      ),
      time: data.time,
      exceptionText: masked(data.exception ?? data.error),
      // The app can build a stack trace from text that carries data.
      stackTraceText: masked(data.stackTrace),
    );
  }

  /// How many errors [history] holds, without masking them.
  static int countIn(List<TalkerData> history) =>
      history.where((data) => kindOf(data) != null).length;

  /// The whole entry as text, for the clipboard.
  String toCopyText() =>
      ['[$kind] $time', message, ?exceptionText, ?stackTraceText].join('\n');

  /// What kind of error [data] is ("Uncaught error", "Logged error"), or
  /// null when it is not one the kit lists. The one rule for the Errors
  /// tool and the timeline. A failed HTTP call's log line is not one: the
  /// network inspector and the timeline record the call itself.
  static String? kindOf(TalkerData data) {
    if (data is TalkerError) return 'Uncaught error';
    if (data is TalkerException) return 'Uncaught exception';
    if (data.key == TalkerKey.httpError) return null;
    return switch (data.logLevel) {
      LogLevel.critical => 'Critical',
      LogLevel.error => 'Logged error',
      _ => null,
    };
  }
}
