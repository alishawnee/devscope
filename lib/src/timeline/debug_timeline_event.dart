import 'package:flutter/foundation.dart';

/// What kind of step a [DebugTimelineEvent] records.
enum DebugTimelineEventKind {
  screen,
  tap,
  network,
  error,
  lifecycle;

  String get label => switch (this) {
    screen => 'Screens',
    tap => 'Taps',
    network => 'Calls',
    error => 'Errors',
    lifecycle => 'App',
  };
}

/// One step of what happened in the app, already masked.
@immutable
class DebugTimelineEvent {
  const DebugTimelineEvent({
    required this.kind,
    required this.at,
    required this.title,
    this.detail,
  });

  final DebugTimelineEventKind kind;
  final DateTime at;
  final String title;
  final String? detail;

  /// `12:04:05.120  [Taps] Tap: Continue (detail)`.
  String toLine() {
    final time = at.toLocal().toIso8601String().split('T').last;
    final detailText = detail == null ? '' : ' ($detail)';
    return '$time  [${kind.label}] $title$detailText';
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'at': at.toUtc().toIso8601String(),
    'title': title,
    if (detail != null) 'detail': detail,
  };
}
