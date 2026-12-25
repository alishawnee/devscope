import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
import 'package:flutter/foundation.dart';

/// Asks [DebugAppRestartScope] to rebuild the whole app: a fresh state
/// container (new API clients for the current environment, no cached
/// state), a new router at splash, and the debug button attached again.
///
/// Listeners of this notifier hear the request; listeners of [restarted]
/// hear that the new app is built (the bug button attaches itself again
/// then).
class DebugAppRestart extends ChangeNotifier {
  static final DebugAppRestart instance = DebugAppRestart();

  final _RestartedSignal _restarted = _RestartedSignal();

  /// Notifies once the restarted app is built, its navigator included.
  Listenable get restarted => _restarted;

  /// Whether anything answers [restart]: a [DebugAppRestartScope], or the
  /// app's own listener.
  bool get isHandled => hasListeners;

  /// Asks for a restart.
  ///
  /// The app gets its own theme back first, while it is still there: the
  /// panel turned it dark, and closes only once the old app is gone.
  void restart() {
    DebugDarkModeLock.restoreNow();
    notifyListeners();
  }

  /// Called by [DebugAppRestartScope] once the new app is built.
  void markRestarted() => _restarted.fire();

  @override
  void dispose() {
    _restarted.dispose();
    super.dispose();
  }
}

class _RestartedSignal extends ChangeNotifier {
  void fire() => notifyListeners();
}
