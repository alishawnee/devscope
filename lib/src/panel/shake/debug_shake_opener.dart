import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
import 'package:devscope/src/panel/shake/debug_shake_detector.dart';
import 'package:flutter/widgets.dart';

/// Opens the panel when the device is shaken: owns the shake detector, and
/// the rules around it.
///
/// - Nothing counts while the panel is open.
/// - Closing the panel waits the cooldown again, so the jolts of the shake
///   that opened it never reopen it.
/// - Coming back to the foreground waits the warm-up again: the motion
///   sensor restarts, and spikes, then.
abstract final class DebugShakeOpener {
  static DebugShakeDetector? _detector;
  static AppLifecycleListener? _lifecycleListener;

  /// Starts listening; stops a previous start first.
  static void start() {
    stop();
    final detector = DebugShakeDetector(
      onShake: _openPanel,
      isPaused: () => DebugPanelState.isOpen.value,
    );
    _detector = detector;
    DebugPanelState.isOpen.addListener(_restartCooldownOnClose);
    _lifecycleListener = AppLifecycleListener(onResume: detector.restartWarmUp);
    detector.start();
  }

  /// Whether a shake opens the panel now; for tests.
  @visibleForTesting
  static bool get isListening => _detector != null;

  /// Stops listening. Does nothing when not started.
  static void stop() {
    DebugPanelState.isOpen.removeListener(_restartCooldownOnClose);
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    _detector?.stop();
    _detector = null;
  }

  static void _openPanel() {
    // Says why the panel opened, should it open without a shake.
    DebugKitRuntime.talker.info('Debug panel: opened by a shake of the device');
    unawaited(DebugPanelAttacher.openPanel());
  }

  static void _restartCooldownOnClose() {
    if (!DebugPanelState.isOpen.value) _detector?.restartCooldown();
  }
}
