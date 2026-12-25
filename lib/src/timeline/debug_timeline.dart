import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:devscope/src/shared/debug_ring_buffer.dart';
import 'package:devscope/src/shared/debug_text_cut.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter/foundation.dart';

/// The steps that led to now: screens, taps, calls, errors and app state
/// changes, oldest first, the last [capacity] only, in memory only. Every
/// text is masked and cut short before it is kept.
class DebugTimeline extends ChangeNotifier with DebugBuildSafeNotifier {
  DebugTimeline({this.capacity = defaultCapacity, this._clock = DateTime.now})
    : _events = DebugRingBuffer<DebugTimelineEvent>(capacity);

  static const int defaultCapacity = 300;

  /// The longest title or detail kept.
  static const int maxTextLength = 120;

  /// The timeline the kit records into.
  static final DebugTimeline instance = DebugTimeline();

  final int capacity;
  final DebugRingBuffer<DebugTimelineEvent> _events;
  final DateTime Function() _clock;

  /// Oldest first.
  List<DebugTimelineEvent> get events => _events.items;

  /// Newest first.
  List<DebugTimelineEvent> get newestFirst => _events.newestFirst;

  /// Adds a step, masked. A no-op when the kit is off.
  void record(DebugTimelineEventKind kind, String title, {String? detail}) {
    // With the Timeline tool hidden, nothing is recorded for it.
    if (!DebugKit.isEnabled ||
        DebugKitRuntime.isHidden(DebugBuiltInModuleIds.timeline)) {
      return;
    }
    _events.add(
      DebugTimelineEvent(
        kind: kind,
        at: _clock(),
        title: _clean(title),
        detail: detail == null ? null : _clean(detail),
      ),
    );
    notifyListenersSafely();
  }

  void clear() {
    _events.clear();
    notifyListenersSafely();
  }

  /// The timeline as text, one step per line, oldest first.
  String toText() => [for (final event in events) event.toLine()].join('\n');

  static String _clean(String text) {
    final singleLine = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final masked = SensitiveDataRedactor.standard.truncateAndMask(singleLine);
    if (masked.length <= maxTextLength) return masked;
    final end = debugSafeCutEnd(masked, maxTextLength - 1);
    return '${masked.substring(0, end)}…';
  }
}
