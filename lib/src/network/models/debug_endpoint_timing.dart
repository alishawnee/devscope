import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/replay/debug_network_resender.dart';

/// How the endpoints are ordered, the slowest first.
enum DebugEndpointOrder {
  average('Average'),
  longest('Longest'),
  total('Total');

  const DebugEndpointOrder(this.label);

  final String label;
}

/// How long the app waited for one endpoint, over its captured calls.
class DebugEndpointTiming {
  DebugEndpointTiming._(this.method, this.host, this.path);

  final String method;
  final String host;

  /// With its ids as `{id}`: `/v1/orders/{id}`.
  final String path;

  int _callCount = 0;

  /// The calls that waited for the server: only their times count.
  int _timedCount = 0;
  int _failedCount = 0;
  Duration _total = Duration.zero;
  Duration _longest = Duration.zero;
  late DebugNetworkCall _slowestCall;

  int get callCount => _callCount;

  /// The calls with a 4xx, a 5xx or no answer.
  int get failedCount => _failedCount;

  Duration get total => _total;
  Duration get average => _total ~/ _timedCount;
  Duration get longest => _longest;
  DebugNetworkCall get slowestCall => _slowestCall;

  void _add(DebugNetworkCall call, Duration duration) {
    _callCount++;
    if (call.outcome != DebugNetworkCallOutcome.success) _failedCount++;
    if (!_waitedForServer(call)) return;
    if (_timedCount == 0 || duration > _longest) {
      _longest = duration;
      _slowestCall = call;
    }
    _timedCount++;
    _total += duration;
  }

  Duration _by(DebugEndpointOrder order) => switch (order) {
    DebugEndpointOrder.average => average,
    DebugEndpointOrder.longest => longest,
    DebugEndpointOrder.total => total,
  };

  /// `GET /v1/orders/{id}`.
  String get name => '$method $path';

  /// `average 1.8 s · longest 4.2 s · 12 calls · 2 failed`.
  String get summary => [
    'average ${debugWaitLabel(average)}',
    'longest ${debugWaitLabel(longest)}',
    callCount == 1 ? '1 call' : '$callCount calls',
    if (failedCount > 0) '$failedCount failed',
  ].join(' · ');
}

/// `90 ms`, `1.8 s`.
String debugWaitLabel(Duration duration) => duration.inMilliseconds < 1000
    ? '${duration.inMilliseconds} ms'
    : '${(duration.inMilliseconds / 1000).toStringAsFixed(1)} s';

/// The endpoints of [calls], the slowest first by [order].
///
/// Only real waits count: a call still pending, answered by a mock, or
/// delayed or failed by the network chaos says nothing about the server, and
/// one the app cancelled was not waited for. A call that never reached the
/// server (no connection) counts as failed, its time does not: it fails at
/// once, and would make a slow endpoint look fast.
List<DebugEndpointTiming> debugEndpointTimings(
  Iterable<DebugNetworkCall> calls, {
  DebugEndpointOrder order = DebugEndpointOrder.average,
}) {
  final timings = <(String, String, String), DebugEndpointTiming>{};
  for (final call in calls) {
    final duration = call.duration;
    if (duration == null ||
        call.isPending ||
        call.mock != null ||
        call.injectedFault != null ||
        _isCancelled(call)) {
      continue;
    }
    final method = call.method.toUpperCase();
    final path = _endpointPathOf(call.path);
    timings
        .putIfAbsent((
          method,
          call.host,
          path,
        ), () => DebugEndpointTiming._(method, call.host, path))
        ._add(call, duration);
  }
  return [
    for (final timing in timings.values)
      if (timing._timedCount > 0) timing,
  ]..sort((a, b) => b._by(order).compareTo(a._by(order)));
}

/// Whether [call] got an answer, or waited for one until its timeout.
bool _waitedForServer(DebugNetworkCall call) {
  if (call.statusCode != null) return true;
  final error = call.errorDescription?.toLowerCase() ?? '';
  return error.contains('timeout') || error.contains('timed out');
}

bool _isCancelled(DebugNetworkCall call) =>
    call.statusCode == null &&
    (call.errorDescription?.toLowerCase().contains('cancel') ?? false);

/// Four digits or more in a segment: an order's `ORD-20451`, not `v2`.
final RegExp _numberedSegment = RegExp(r'(\d\D*){4}');

/// [path] with its ids as `{id}`, those cut by the masking and those with
/// letters too: each call would else be an endpoint of its own.
String _endpointPathOf(String path) => DevMockImportPaths.generalize(
  [
    for (final segment in path.split('/'))
      segment.contains('%') ||
              _numberedSegment.hasMatch(segment) ||
              DebugNetworkResender.containsMask(segment)
          ? '0'
          : segment,
  ].join('/'),
);
