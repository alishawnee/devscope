import 'dart:convert';

import 'package:devscope/src/logger/dev_log_level.dart';
import 'package:flutter/foundation.dart' show immutable;

/// One log line, masked, as every `DevLogSink` receives it.
///
/// `DevLogger` builds it after masking: its [tag], message, error, stack
/// trace, [caller] and fields hold only masked text, so a sink never sees
/// what the app logged raw. It cannot be changed: [maskedFields], and every
/// map and list inside it, are unmodifiable.
@immutable
class DevLogRecord {
  /// A record holding [maskedFields] as an unmodifiable copy.
  ///
  /// `DevLogger` builds the records it sends; build one yourself only to
  /// test a sink. Nothing passed here is masked.
  DevLogRecord({
    required this.time,
    required this.level,
    required this.tag,
    required this.maskedMessage,
    this.maskedError,
    this.errorType,
    this.maskedStackTrace,
    Map<String, Object?> maskedFields = const {},
    this.sequence = 0,
    this.repeats = 0,
    this.caller,
  }) : maskedFields = _frozen(maskedFields) as Map<String, Object?>;

  /// When it was logged.
  final DateTime time;

  /// How important it is.
  final DevLogLevel level;

  /// The logger's tag (`payments.card`), masked; empty for `DevLogger.root`.
  final String tag;

  /// The message, masked. A message over 256K characters keeps only its
  /// masked start and its length.
  final String maskedMessage;

  /// The error's text (its `toString()`), masked; null without an error.
  final String? maskedError;

  /// The error's type name (`StateError`); null without an error. It is a
  /// type name, not data, so it is not masked; in an obfuscated build it
  /// is obfuscated too.
  final String? errorType;

  /// The stack trace's text, masked; null without one. When an `Error` is
  /// logged without a stack trace, it is the error's own.
  final String? maskedStackTrace;

  /// The fields, masked: a field named like a secret (`pin`, `token`) is
  /// replaced whole, a personal one (`phone`, `iban`) keeps its last four
  /// characters, and every text value is scanned like the message. Values
  /// are JSON values: text, numbers, booleans, null, lists and maps.
  final Map<String, Object?> maskedFields;

  /// Its number among the records the logger sent, from 1; 0 for a record
  /// built by hand.
  final int sequence;

  /// How many identical records were collapsed into this one by
  /// `DevLoggerConfig.dedupeWindow`; 0 for an ordinary record.
  final int repeats;

  /// Where it was logged (`package:app/payments/card_screen.dart:42:7`),
  /// masked, when `DevLoggerConfig.includeCallerTag` is on; null otherwise.
  final String? caller;

  /// [maskedStackTrace] as a `StackTrace`, for a crash reporter that takes
  /// one; null without a stack trace.
  StackTrace? toStackTrace() {
    final stackTrace = maskedStackTrace;
    return stackTrace == null ? null : StackTrace.fromString(stackTrace);
  }

  /// The record as text: `tag: message`, the repeat count and the fields as
  /// JSON, then the caller, the error and the stack trace on lines of their
  /// own.
  ///
  /// [prettyFields] indents the fields, one per line;
  /// [includesStackTrace] false leaves the stack trace out, and
  /// [includesTag] false the `tag: ` prefix (for an output that shows the
  /// tag apart, as the Logs tool does).
  String toText({
    bool prettyFields = false,
    bool includesStackTrace = true,
    bool includesTag = true,
  }) {
    final buffer = StringBuffer();
    if (includesTag && tag.isNotEmpty) buffer.write('$tag: ');
    buffer.write(maskedMessage);
    if (repeats > 0) buffer.write(' (repeated $repeats more times)');
    if (maskedFields.isNotEmpty) buffer.write(' ${_fieldsText(prettyFields)}');
    final caller = this.caller;
    if (caller != null) buffer.write('\nat $caller');
    final error = maskedError;
    if (error != null) buffer.write('\n${errorType ?? 'Error'}: $error');
    final stackTrace = maskedStackTrace;
    if (includesStackTrace && stackTrace != null) {
      buffer.write('\n$stackTrace');
    }
    return buffer.toString();
  }

  /// The record as JSON, every value masked: for a backend or a file.
  Map<String, Object?> toJson() => {
    'time': time.toIso8601String(),
    'level': level.name,
    'tag': tag,
    'message': maskedMessage,
    if (maskedError != null) 'error': maskedError,
    if (errorType != null) 'errorType': errorType,
    if (maskedStackTrace != null) 'stackTrace': maskedStackTrace,
    if (maskedFields.isNotEmpty) 'fields': maskedFields,
    'sequence': sequence,
    if (repeats > 0) 'repeats': repeats,
    if (caller != null) 'caller': caller,
  };

  @override
  String toString() => '[${level.name}] ${toText(includesStackTrace: false)}';

  String _fieldsText(bool pretty) {
    const compact = JsonEncoder();
    const indented = JsonEncoder.withIndent('  ');
    try {
      return (pretty ? indented : compact).convert(maskedFields);
    } catch (_) {
      // A double that JSON cannot hold (NaN, infinity).
      return maskedFields.toString();
    }
  }

  /// [value] with every map and list in it made unmodifiable.
  static Object? _frozen(Object? value) {
    if (value is List) return List<Object?>.unmodifiable(value.map(_frozen));
    if (value is! Map) return value;
    final copy = <String, Object?>{};
    for (final entry in value.entries) {
      copy['${entry.key}'] = _frozen(entry.value);
    }
    return Map<String, Object?>.unmodifiable(copy);
  }
}
