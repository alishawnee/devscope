import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/qa/debug_qa_lock.dart';
import 'package:devscope/src/qa/debug_qa_policy.dart';
import 'package:devscope/src/qa/debug_qa_screens.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// What every way into the panel checks first: whether the kit is inert,
/// whether a QA build talks to production, and the access gate
/// (`DevScopeConfig.qaAccess`).
abstract final class DebugQaGate {
  /// Whether there is anything to check: a QA build, an access gate, or an
  /// inert kit. A debug build without `qaAccess` opens as it always did.
  static bool get applies =>
      DebugKitRuntime.isQaBuild ||
      DebugQaPolicy.inertNow != null ||
      DebugKitRuntime.config.qaAccess != null;

  /// Whether the panel may open on [navigator] now. Logs why not when the
  /// kit is inert, shows why not when the app talks to production, and asks
  /// the access gate when it is locked.
  static Future<bool> allowsOpening(NavigatorState navigator) async {
    final inertReason = DebugQaPolicy.inertNow;
    if (inertReason != null) {
      DebugQaPolicy.warnOnce(
        inertReason,
        talker: DebugKitRuntime.configuredTalker,
      );
      return false;
    }
    final config = DebugKitRuntime.config;
    final refusal = DebugQaPolicy.openRefusal(config);
    if (refusal != null) {
      DebugKitRuntime.talker.warning('Debug panel refused: $refusal');
      await navigator.push(
        debugKitRoute<void>(
          builder: (context) => DebugQaRefusalScreen(reason: refusal),
        ),
      );
      return false;
    }
    final access = config.qaAccess;
    if (access == null || DebugQaLock.isUnlocked) return true;
    final unlock = access.unlock;
    if (unlock != null) {
      bool isAllowed;
      try {
        isAllowed = await unlock(navigator.context);
      } catch (error, stackTrace) {
        DebugKitRuntime.talker.warning(
          'Debug panel: the QA access check failed',
          error,
          stackTrace,
        );
        isAllowed = false;
      }
      if (isAllowed) DebugQaLock.markUnlocked();
      return isAllowed;
    }
    final isUnlocked = await navigator.push<bool>(
      debugKitRoute<bool>(
        builder: (context) => DebugQaPinScreen(access: access),
      ),
    );
    return isUnlocked == true && DebugQaLock.isUnlocked;
  }

  /// Why the debug home must not show now (it can be pushed by the app
  /// itself, past the opener): the kit is inert, the app talks to
  /// production in a QA build, or the access gate is locked. Null when it
  /// may show.
  static String? homeBlockedReason() {
    final inertReason = DebugQaPolicy.inertNow;
    if (inertReason != null) return inertReason;
    final config = DebugKitRuntime.config;
    final refusal = DebugQaPolicy.openRefusal(config);
    if (refusal != null) return refusal;
    if (config.qaAccess != null && !DebugQaLock.isUnlocked) {
      return 'it is locked. Open it from the bug button, which asks for '
          'the QA access first.';
    }
    return null;
  }
}
