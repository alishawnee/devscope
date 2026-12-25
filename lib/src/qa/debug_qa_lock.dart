import 'dart:math' as math;

import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/qa/devscope_qa_access.dart';
import 'package:flutter/widgets.dart';

/// The result of a PIN try.
enum DebugQaPinResult {
  /// The PIN was right: the panel is unlocked.
  unlocked,

  /// The PIN was wrong.
  wrong,

  /// Too many wrong PINs: the try was not checked
  /// ([DebugQaLock.retryIn] says how long to wait).
  waiting,
}

/// Whether the QA access gate (`DevScopeConfig.qaAccess`) is unlocked,
/// in memory only: a restart of the app locks it.
///
/// It locks again once the panel was closed, or the app was in the
/// background, for `DevScopeQaAccess.lockAfter`. While the panel is open
/// it stays unlocked.
abstract final class DebugQaLock {
  static DateTime? _lastActiveAt;
  static DateTime? _backgroundAt;
  static int _wrongPins = 0;
  static DateTime? _retryAt;
  static AppLifecycleListener? _lifecycleListener;
  static Duration _lockAfter = const Duration(minutes: 5);
  static VoidCallback? _onLock;

  /// The first wait after the free attempts, doubled after each wrong PIN.
  static const Duration firstWait = Duration(seconds: 30);

  /// The longest wait between two tries.
  static const Duration maxWait = Duration(minutes: 15);

  /// Whether the gate is unlocked now.
  static bool get isUnlocked {
    final lastActiveAt = _lastActiveAt;
    if (lastActiveAt == null) return false;
    if (DebugPanelState.isOpen.value && _backgroundAt == null) return true;
    final idle = DebugQaBuild.now().difference(lastActiveAt);
    if (idle >= _lockAfter) {
      _lastActiveAt = null;
      return false;
    }
    return true;
  }

  /// How long until the next PIN try is checked; null when it can be now.
  static Duration? get retryIn {
    final retryAt = _retryAt;
    if (retryAt == null) return null;
    final left = retryAt.difference(DebugQaBuild.now());
    return left > Duration.zero ? left : null;
  }

  /// Checks [pin] against [access], with the backoff after
  /// `DevScopeQaAccess.freeAttempts` wrong ones.
  static DebugQaPinResult tryPin(DevScopeQaAccess access, String pin) {
    if (retryIn != null) return DebugQaPinResult.waiting;
    if (access.matchesPin(pin)) {
      _wrongPins = 0;
      _retryAt = null;
      markUnlocked();
      return DebugQaPinResult.unlocked;
    }
    _wrongPins++;
    final int overFree = _wrongPins - math.max(0, access.freeAttempts);
    if (overFree >= 0) {
      final int factor = 1 << math.min(overFree, 10);
      final wait = firstWait * factor;
      _retryAt = DebugQaBuild.now().add(wait > maxWait ? maxWait : wait);
    }
    return DebugQaPinResult.wrong;
  }

  /// Unlocks the gate (the callback said yes, or the PIN was right).
  static void markUnlocked() {
    _lastActiveAt = DebugQaBuild.now();
    _backgroundAt = null;
  }

  /// Locks the gate.
  static void lock() {
    _lastActiveAt = null;
  }

  /// Starts the auto-lock for [access]: [onLock] runs when the app comes
  /// back after [DevScopeQaAccess.lockAfter] in the background, to close
  /// a panel left open.
  static void start(DevScopeQaAccess access, {VoidCallback? onLock}) {
    stop();
    _lockAfter = access.lockAfter;
    _onLock = onLock;
    DebugPanelState.isOpen.addListener(_touch);
    _lifecycleListener = AppLifecycleListener(
      onHide: didGoToBackground,
      onShow: didComeBack,
    );
  }

  /// Stops the auto-lock. Does nothing when not started.
  static void stop() {
    DebugPanelState.isOpen.removeListener(_touch);
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    _onLock = null;
  }

  /// The panel opened or closed: the idle time counts from now.
  static void _touch() {
    if (_lastActiveAt != null) _lastActiveAt = DebugQaBuild.now();
  }

  /// The app went to the background.
  @visibleForTesting
  static void didGoToBackground() {
    _backgroundAt ??= DebugQaBuild.now();
  }

  /// The app came back: locks, and closes the panel, after
  /// [DevScopeQaAccess.lockAfter] away.
  @visibleForTesting
  static void didComeBack() {
    final backgroundAt = _backgroundAt;
    _backgroundAt = null;
    if (backgroundAt == null || _lastActiveAt == null) return;
    if (DebugQaBuild.now().difference(backgroundAt) < _lockAfter) return;
    lock();
    _onLock?.call();
  }

  /// Locked, no wrong PIN, auto-lock stopped; for `DevScope.reset`.
  static void reset() {
    stop();
    _lastActiveAt = null;
    _backgroundAt = null;
    _wrongPins = 0;
    _retryAt = null;
    _lockAfter = const Duration(minutes: 5);
  }
}
