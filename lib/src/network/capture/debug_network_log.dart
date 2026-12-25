import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:flutter/foundation.dart';

/// The calls the debug network inspector shows: the last [capacity] HTTP
/// calls of every app client, in memory only, already masked.
///
/// One per app, like `Logger`, because the Dio clients that feed it are
/// built outside any widget. Screens take it as an optional parameter
/// (tests pass their own) and rebuild on its notifications.
///
/// The calls are kept by id, oldest first, so finding, completing and
/// dropping a call copies nothing; [calls] is built once per change.
class DebugNetworkLog extends ChangeNotifier with DebugBuildSafeNotifier {
  DebugNetworkLog({this.capacity = defaultCapacity})
    : assert(capacity > 0, 'The log keeps at least one call');

  static final DebugNetworkLog instance = DebugNetworkLog();

  static const int defaultCapacity = 500;

  final int capacity;

  /// Oldest first: a map literal keeps the order its keys were added in.
  final Map<int, DebugNetworkCall> _callsById = {};
  int _lastCallId = 0;

  /// [calls], built on the first read after a change.
  List<DebugNetworkCall>? _newestFirst;

  /// Newest first. The same list until the log changes.
  List<DebugNetworkCall> get calls =>
      _newestFirst ??= List.unmodifiable(_callsById.values.toList().reversed);

  int nextCallId() => ++_lastCallId;

  void recordStarted(DebugNetworkCall call) {
    // Added again, a call moves to the newest end.
    _callsById.remove(call.id);
    _callsById[call.id] = call;
    if (_callsById.length > capacity) {
      _callsById.remove(_callsById.keys.first);
    }
    _changed();
  }

  /// Swaps the pending call with the same id for [completedCall], in place.
  /// A call already dropped from the log is ignored.
  void recordCompleted(DebugNetworkCall completedCall) {
    if (!_callsById.containsKey(completedCall.id)) return;
    _callsById[completedCall.id] = completedCall;
    _changed();
  }

  DebugNetworkCall? callById(int callId) => _callsById[callId];

  /// Empties the list; ids go on counting, so a call still in flight
  /// never shares its id with a new one.
  void clear() {
    _callsById.clear();
    _changed();
  }

  /// Empties the list and counts ids from the start again; for
  /// `DevScope.reset`, when no call is in flight.
  void reset() {
    _lastCallId = 0;
    clear();
  }

  void _changed() {
    _newestFirst = null;
    notifyListenersSafely();
  }
}
