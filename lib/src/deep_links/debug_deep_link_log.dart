import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/deep_links/debug_deep_link.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:devscope/src/shared/debug_ring_buffer.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter/foundation.dart';

/// A link opened from the Deep links tool, and where it took the app.
class DebugOpenedLink {
  DebugOpenedLink({required this.link, required this.at});

  /// As it was opened, for opening it again. Show [shownLink].
  final Uri link;
  final DateTime at;

  late final String shownLink = maskedDebugDeepLink(link);

  /// The app's route shortly after the link was opened, masked; null until
  /// then, and when the app gives no `currentRouteLocation`.
  String? landedOn;

  /// Whether that is the route the app was on before.
  bool hasStayed = false;

  /// Why the app could not open it, masked.
  String? error;

  String get outcome {
    if (error case final error?) return 'Failed: $error';
    if (landedOn case final landedOn?) {
      return hasStayed ? 'Stayed on $landedOn' : 'Landed on $landedOn';
    }
    return 'Handed to the app';
  }
}

/// Opens links through `DevScopeConfig.openDeepLink` and keeps the last
/// [capacity], in memory only.
class DebugDeepLinkLog extends ChangeNotifier with DebugBuildSafeNotifier {
  DebugDeepLinkLog({this._clock = DateTime.now});

  static const int capacity = 20;

  /// How long the app has to show the link's screen before its route is
  /// read.
  static const Duration settleTime = Duration(seconds: 1);

  static final DebugDeepLinkLog instance = DebugDeepLinkLog();

  final DateTime Function() _clock;
  final DebugRingBuffer<DebugOpenedLink> _links = DebugRingBuffer(capacity);

  List<DebugOpenedLink> get newestFirst => _links.newestFirst;

  /// Hands [link] to the app, then reads where it landed. A failing handler
  /// is logged and kept on the entry, never thrown.
  ///
  /// The handler is not waited for: go_router's `push` ends only when the
  /// pushed screen is closed.
  Future<void> open(Uri link) async {
    final openDeepLink = DebugKitRuntime.config.openDeepLink;
    if (openDeepLink == null) return;
    final opened = DebugOpenedLink(link: link, at: _clock());
    _links.add(opened);
    notifyListenersSafely();
    DebugTimeline.instance.record(
      DebugTimelineEventKind.lifecycle,
      'Deep link opened from the panel',
      detail: opened.shownLink,
    );
    final routeBefore = _routeNow();
    unawaited(_handOver(openDeepLink, opened));
    await Future<void>.delayed(settleTime);
    final route = _routeNow();
    // With another link opened meanwhile, the route is that one's.
    if (route == null || !identical(newestFirst.firstOrNull, opened)) return;
    opened
      ..landedOn = SensitiveDataRedactor.standard.redactText(route)
      ..hasStayed = route == routeBefore;
    notifyListenersSafely();
  }

  Future<void> _handOver(
    FutureOr<void> Function(Uri link) openDeepLink,
    DebugOpenedLink opened,
  ) async {
    try {
      await openDeepLink(opened.link);
    } catch (error, stackTrace) {
      final maskedError = SensitiveDataRedactor.standard.truncateAndMask(
        '$error',
      );
      DebugKitRuntime.talker.error(
        'Debug deep links: the app could not open ${opened.shownLink}',
        maskedError,
        stackTrace,
      );
      opened.error = maskedError;
      notifyListenersSafely();
    }
  }

  /// The app's route, not masked; null when the app gives none, or cannot
  /// now: the last known one would be a wrong answer here.
  static String? _routeNow() {
    try {
      return DebugKitRuntime.config.currentRouteLocation?.call();
    } catch (_) {
      return null;
    }
  }

  void clear() {
    _links.clear();
    notifyListenersSafely();
  }
}
