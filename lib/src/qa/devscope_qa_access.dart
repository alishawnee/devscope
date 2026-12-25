import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';

/// Unlocks the panel for the tester: shows the app's own prompt (a
/// biometric check, SSO) and returns whether the tester may open it.
typedef DevScopeQaUnlock = Future<bool> Function(BuildContext context);

/// Who may open the debug panel, and how a QA build behaves
/// (`DevScopeConfig.qaAccess`).
///
/// Required in a QA build (`DebugKit.isQaBuild`): without it the panel
/// stays inert. Optional in a debug build, where it is off unless given.
///
/// ```dart
/// qaAccess: DevScopeQaAccess.pin(
///   // From the CI secret, never the PIN itself in source control.
///   const String.fromEnvironment('DEVSCOPE_QA_PIN_SHA256'),
///   productionHosts: {'api.example.com'},
/// ),
/// ```
///
/// The gate is a speed bump for a lost or shared device, not a security
/// control: anyone holding the app binary can patch it out or brute-force
/// a short PIN from its hash. What keeps a QA build safe is that it never
/// reaches a store, talks to test backends, and expires.
@immutable
class DevScopeQaAccess {
  /// A PIN or passphrase, checked against [pinSha256] (the SHA-256 of its
  /// UTF-8 bytes, as 64 hex digits: `printf %s '<pin>' | shasum -a 256`).
  ///
  /// A hash that is not 64 hex digits leaves the panel inert (with a
  /// warning in the log).
  const DevScopeQaAccess.pin(
    String this.pinSha256, {
    this.lockAfter = const Duration(minutes: 5),
    this.productionHosts = const {},
    this.opensOnShake = false,
    this.freeAttempts = 3,
  }) : unlock = null;

  /// The app's own check (for example `local_auth`'s biometric prompt, or
  /// an SSO sign-in): [unlock] returns true to open the panel. An error it
  /// throws counts as false.
  const DevScopeQaAccess.callback(
    DevScopeQaUnlock this.unlock, {
    this.lockAfter = const Duration(minutes: 5),
    this.productionHosts = const {},
    this.opensOnShake = false,
  }) : pinSha256 = null,
       freeAttempts = 3;

  /// The SHA-256 of the PIN, as hex; null for [DevScopeQaAccess.callback].
  final String? pinSha256;

  /// The app's check; null for [DevScopeQaAccess.pin].
  final DevScopeQaUnlock? unlock;

  /// How long the panel stays unlocked once closed, or with the app in the
  /// background: past it, the gate asks again (and a panel left open when
  /// the app went to the background is closed). Kept in memory only, so a
  /// restart of the app locks it too.
  final Duration lockAfter;

  /// In a QA build, the hosts of production: the panel refuses to open
  /// while `DebugKitEnvironmentInfo.baseUrl`'s host is one of them or a
  /// subdomain of one (`api.example.com` also matches
  /// `eu.api.example.com`). The panel also refuses while
  /// `DebugKitEnvironmentInfo.isProduction` is true.
  final Set<String> productionHosts;

  /// In a QA build, whether a shake opens the panel (still behind the
  /// gate). Off by default; `DevScopeConfig.opensOnShake` must be on too.
  final bool opensOnShake;

  /// Wrong PINs allowed before each further try waits: 30 seconds, then
  /// twice as long after each wrong PIN, up to 15 minutes.
  final int freeAttempts;

  /// Whether [pinSha256] is 64 hex digits; true for a callback.
  bool get isValid {
    final hash = pinSha256;
    return hash == null || _hexDigest.hasMatch(hash.trim());
  }

  static final RegExp _hexDigest = RegExp(r'^[0-9a-fA-F]{64}$');

  /// The SHA-256 of [pin] as [DevScopeQaAccess.pin] takes it; for tests
  /// and tools. Compute it once, outside the app: never ship the PIN.
  static String sha256Hex(String pin) =>
      sha256.convert(utf8.encode(pin)).toString();

  /// Whether [pin] is the PIN, compared in constant time; false for a
  /// callback or a hash that is not valid.
  bool matchesPin(String pin) {
    final hash = pinSha256;
    if (hash == null || !isValid) return false;
    final expected = _hexBytes(hash.trim().toLowerCase());
    final actual = sha256.convert(utf8.encode(pin)).bytes;
    var difference = expected.length ^ actual.length;
    for (var i = 0; i < expected.length && i < actual.length; i++) {
      difference |= expected[i] ^ actual[i];
    }
    return difference == 0;
  }

  static List<int> _hexBytes(String hex) => [
    for (var i = 0; i + 1 < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ];
}
