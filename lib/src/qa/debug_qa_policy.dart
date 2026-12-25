import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/environment/debug_production.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:flutter/foundation.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// The rules of a QA build (`DebugKit.isQaBuild`) that depend on the
/// app's configuration: whether the kit may run at all, and whether the
/// panel may open now.
abstract final class DebugQaPolicy {
  /// Why `DevScope.configure` left the kit inert; null when it did not.
  static String? _configureRefusal;

  static final Set<String> _warned = {};

  /// Why the kit must stay inert with [config]: an expiry that does not
  /// allow it, or no valid access gate in a QA build. Null when it may
  /// run, and always in a debug build (but for a PIN hash that is not
  /// valid).
  static String? inertReason(DevScopeConfig config) {
    final access = config.qaAccess;
    if (access != null && !access.isValid) {
      return 'DevScopeQaAccess.pin was given a hash that is not 64 hex '
          'digits (the SHA-256 of the PIN)';
    }
    if (!DebugQaBuild.isQaBuild) return null;
    final expiryProblem = DebugQaBuild.expiryProblem;
    if (expiryProblem != null) return expiryProblem;
    if (access == null) {
      return 'a QA build needs DevScopeConfig.qaAccess (a PIN or the '
          'app\'s own check)';
    }
    return null;
  }

  /// Called by `DevScope.configure`: keeps [reason] (null to clear it).
  static void refuseAtConfigure(String? reason) => _configureRefusal = reason;

  /// Whether the kit may run now: in a QA build, `configure` did not
  /// refuse it and the expiry still allows it (it is read again on every
  /// call, so a running app stops at midnight of the last day).
  static bool get allowsKit {
    if (_configureRefusal != null) return false;
    if (!DebugQaBuild.isQaBuild) return true;
    return DebugQaBuild.expiryProblem == null;
  }

  /// Why the panel stays inert now; null when it may run.
  static String? get inertNow =>
      _configureRefusal ?? DebugQaBuild.expiryProblem;

  /// Why the panel must not open with [config] now: in a QA build, the app
  /// talks to production. Null when it may open.
  static String? openRefusal(DevScopeConfig config) {
    if (!DebugQaBuild.isQaBuild) return null;
    final environment = debugReadEnvironment(config);
    if (environment == null) {
      return 'the app could not say which environment it talks to (see its '
          'logs). A QA build opens the panel only against test backends.';
    }
    return productionRefusal(environment, config);
  }

  /// Why a QA build must not run the panel against [environment]: it is
  /// production, by its flag or its host. Null when it may, and in any
  /// other build.
  static String? productionRefusal(
    DebugKitEnvironmentInfo environment,
    DevScopeConfig config,
  ) {
    if (!DebugQaBuild.isQaBuild) return null;
    if (environment.isProduction) {
      return 'the app talks to production (${environment.name}). A QA '
          'build opens the panel only against test backends.';
    }
    final host = Uri.tryParse(environment.baseUrl.trim())?.host.toLowerCase();
    if (host == null || host.isEmpty) return null;
    if (debugIsProductionHost(host, config)) {
      return 'the app talks to $host, a production host. A QA build '
          'opens the panel only against test backends.';
    }
    return null;
  }

  /// Logs [reason] once on [talker] (and with `debugPrint` when [talker]
  /// is null or switched off), as a warning.
  static void warnOnce(String reason, {Talker? talker}) {
    if (!_warned.add(reason)) return;
    final message = 'Debug panel is inert: $reason.';
    if (talker != null && talker.settings.enabled) {
      talker.warning(message);
    } else {
      debugPrint(message);
    }
  }

  /// Logs that this is a QA build, with [DebugKit.qaBuildMarker] (which
  /// the release check looks for in a store build).
  static void announce(Talker talker) {
    talker.info(
      '${DebugKit.qaBuildMarker}: ${DebugQaBuild.badgeText}. Never upload '
      'it to a store.',
    );
  }

  /// Forgets the refusal and the warnings given; for `DevScope.reset`.
  static void reset() {
    _configureRefusal = null;
    _warned.clear();
  }
}
