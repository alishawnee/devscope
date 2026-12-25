import 'package:flutter/foundation.dart';

/// How an uncaught error reached the crash recorder.
enum DebugCrashSource {
  /// `FlutterError.onError`: a build, layout, paint or gesture error.
  flutter,

  /// `PlatformDispatcher.onError`: an async error nothing awaited.
  platform;

  String get label => switch (this) {
    flutter => 'Flutter',
    platform => 'Async',
  };
}

/// One uncaught error, masked, with what led to it. Kept across restarts.
@immutable
class DebugCrash {
  const DebugCrash({
    required this.id,
    required this.at,
    required this.source,
    required this.errorType,
    required this.message,
    required this.stackTrace,
    required this.routeLocation,
    required this.timelineLines,
    this.occurrences = 1,
    this.isFromPreviousRun = false,
    DateTime? lastAt,
  }) : lastAt = lastAt ?? at;

  factory DebugCrash.fromJson(Map<String, dynamic> json) => DebugCrash(
    id: json['id'] as String,
    at: DateTime.parse(json['at'] as String),
    source: DebugCrashSource.values.byName(json['source'] as String),
    errorType: json['errorType'] as String,
    message: json['message'] as String,
    stackTrace: json['stackTrace'] as String,
    routeLocation: json['routeLocation'] as String,
    timelineLines: [
      for (final line in json['timelineLines'] as List<dynamic>) '$line',
    ],
    occurrences: json['occurrences'] as int? ?? 1,
    isFromPreviousRun: true,
    lastAt: switch (json['lastAt']) {
      final String lastAt => DateTime.parse(lastAt),
      _ => null,
    },
  );

  final String id;

  /// When it first happened.
  final DateTime at;

  /// When it last happened: later than [at] once it repeated.
  final DateTime lastAt;
  final DebugCrashSource source;
  final String errorType;
  final String message;

  /// The first lines of the stack trace, masked.
  final String stackTrace;
  final String routeLocation;

  /// The last steps of the timeline before the crash, oldest first.
  final List<String> timelineLines;

  /// How many times the same error came in a row (a layout error repeats
  /// on every frame).
  final int occurrences;

  /// True when it happened before the app last started.
  final bool isFromPreviousRun;

  /// The error type and the first stack frame: two crashes with the same
  /// signature are the same bug.
  String get signature {
    final firstFrame = stackTrace
        .split('\n')
        .firstWhere((line) => line.trim().isNotEmpty, orElse: () => '');
    return '$errorType|$firstFrame';
  }

  /// The same crash, counted once more, last seen [lastAt].
  DebugCrash withOneMoreOccurrence({DateTime? lastAt}) => DebugCrash(
    id: id,
    at: at,
    source: source,
    errorType: errorType,
    message: message,
    stackTrace: stackTrace,
    routeLocation: routeLocation,
    timelineLines: timelineLines,
    occurrences: occurrences + 1,
    isFromPreviousRun: isFromPreviousRun,
    lastAt: lastAt ?? this.lastAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at.toUtc().toIso8601String(),
    'source': source.name,
    'errorType': errorType,
    'message': message,
    'stackTrace': stackTrace,
    'routeLocation': routeLocation,
    'timelineLines': timelineLines,
    'occurrences': occurrences,
    'lastAt': lastAt.toUtc().toIso8601String(),
  };

  /// The crash as text, for sharing and bug reports.
  String toText() => [
    '# Crash: $errorType',
    'When: ${at.toLocal()}${isFromPreviousRun ? ' (previous run)' : ''}',
    'Source: ${source.label}',
    'Screen: $routeLocation',
    if (occurrences > 1)
      'Repeated: $occurrences times, last at ${lastAt.toLocal()}',
    '',
    '## Message',
    message,
    '',
    '## Stack trace',
    stackTrace,
    '',
    '## Steps before the crash',
    if (timelineLines.isEmpty) '(none recorded)' else ...timelineLines,
  ].join('\n');
}
