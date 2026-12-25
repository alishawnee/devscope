import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
// Prefixed: Flutter's foundation exports `internal` only in recent
// versions, and the floor is 3.44.
import 'package:meta/meta.dart' as meta;

/// Runs [callback] now, or after the current frame when a build is under
/// way: a listener that rebuilds may not mark widgets dirty mid-build.
void debugRunOutsideBuild(VoidCallback callback) {
  final scheduler = _schedulerOrNull();
  if (scheduler == null ||
      scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
    callback();
    return;
  }
  scheduler.addPostFrameCallback((_) => callback());
}

/// For a kit store the app feeds while it builds: a navigator observer
/// records a screen while the navigator builds its pages, a provider read in
/// a build starts a request, an error is thrown mid-build. Notifying then
/// would mark the panel's widgets dirty during a build, which Flutter
/// refuses.
///
/// - [notifyListenersSafely] notifies at once, or after the frame when a
///   build is under way.
/// - [notifyListenersAfterBurst] always waits for the current task to end,
///   so a burst of changes (a rebuild updating many providers) notifies
///   once. A microtask runs after the frame's build, never inside it.
@meta.internal
mixin DebugBuildSafeNotifier on ChangeNotifier {
  bool _isNotifyScheduled = false;
  bool _isBurstNotifyScheduled = false;
  bool _isDisposed = false;

  @protected
  void notifyListenersSafely() {
    if (_isNotifyScheduled) return;
    final scheduler = _schedulerOrNull();
    if (scheduler == null ||
        scheduler.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      notifyListeners();
      return;
    }
    _isNotifyScheduled = true;
    scheduler.addPostFrameCallback((_) {
      _isNotifyScheduled = false;
      if (!_isDisposed) notifyListeners();
    });
  }

  @protected
  void notifyListenersAfterBurst() {
    if (_isBurstNotifyScheduled) return;
    _isBurstNotifyScheduled = true;
    scheduleMicrotask(() {
      _isBurstNotifyScheduled = false;
      if (!_isDisposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

/// Null in a plain Dart test that started no Flutter binding.
SchedulerBinding? _schedulerOrNull() {
  try {
    return SchedulerBinding.instance;
  } catch (_) {
    return null;
  }
}
