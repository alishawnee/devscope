import 'package:flutter/foundation.dart';
import 'package:meta/meta.dart' as meta;

/// The one switch for the in-app debug panel (the bug button, its menu, every
/// debug module and the debug routes).
///
/// It is a compile-time constant, so a release build drops the whole panel:
/// nothing at run time can turn it back on. Debug builds have it on, unless
/// they are built with `--dart-define=DEBUG_KIT=false` (for a debug build
/// that must not carry the panel, such as one pointed at production).
///
/// One opt-in exception: an internal QA build ([isQaBuild]), a release or
/// profile build made with `--dart-define=DEVSCOPE_QA_BUILD=true`, for
/// testers on TestFlight or Firebase App Distribution. Without that define
/// (the default) a release build is exactly as before: the kit is off and
/// tree-shaken. A QA build also needs an expiry date ([qaExpires]) and an
/// access gate (`DevScopeConfig.qaAccess`), or the panel stays inert.
/// Never upload a QA build to a store; see the README's "QA builds".
abstract final class DebugKit {
  /// Whether the kit is compiled in: a debug build (unless
  /// `DEBUG_KIT=false`), or a QA build ([isQaBuild]).
  static const bool isEnabled = _isEnabledInDebug || isQaBuild;

  static const bool _isEnabledInDebug = kDebugMode && _isNotSwitchedOff;

  static const bool _isNotSwitchedOff = bool.fromEnvironment(
    compileTimeFlag,
    defaultValue: true,
  );

  /// The `--dart-define` that turns the panel off in a debug build. It
  /// turns a QA build off too: an explicit `DEBUG_KIT=false` always wins.
  static const String compileTimeFlag = 'DEBUG_KIT';

  /// Whether this is an internal QA build: a release or profile build made
  /// with `--dart-define=DEVSCOPE_QA_BUILD=true` (and without
  /// `DEBUG_KIT=false`). False in every debug build, and in every release
  /// build without the define.
  ///
  /// In a QA build the panel opens only while [qaExpires] is today or
  /// later, behind the `DevScopeConfig.qaAccess` gate, and never while
  /// the app talks to production. Shake to open, Edit and resend, mocks
  /// read over `http://` and the VM service extensions are off.
  static const bool isQaBuild =
      !kDebugMode && _isNotSwitchedOff && bool.fromEnvironment(qaBuildFlag);

  /// The `--dart-define` that makes a release build a QA build
  /// ([isQaBuild]). False when not given.
  static const String qaBuildFlag = 'DEVSCOPE_QA_BUILD';

  /// The `--dart-define` with the last day a QA build works, as
  /// `YYYY-MM-DD` (`--dart-define=DEVSCOPE_QA_EXPIRES=2027-01-31`).
  /// Required in a QA build: without it, or with a date that is not valid,
  /// past, or further ahead than [qaMaxDaysFlag] allows, the panel stays
  /// inert.
  static const String qaExpiresFlag = 'DEVSCOPE_QA_EXPIRES';

  /// The `--dart-define` with how many days ahead [qaExpiresFlag] may be:
  /// 60 when not given, never more than 90. A build whose expiry is
  /// further ahead stays inert until it is that close.
  static const String qaMaxDaysFlag = 'DEVSCOPE_QA_MAX_DAYS';

  /// The text compiled into a QA build only, which
  /// `tool/check_release_excludes_debug_kit.sh` looks for: a store build
  /// that holds it fails the check.
  static const String qaBuildMarker = 'devscope QA build';

  /// The raw value of [qaExpiresFlag]; empty when not given.
  static const String qaExpiresDefine = String.fromEnvironment(qaExpiresFlag);

  /// The raw value of [qaMaxDaysFlag].
  static const int qaMaxDaysDefine = int.fromEnvironment(
    qaMaxDaysFlag,
    defaultValue: 60,
  );

  /// The last day a QA build works (a local date, at midnight): the date
  /// given with [qaExpiresFlag]. Null when this is not a QA build or the
  /// date is missing or not a valid `YYYY-MM-DD`.
  static DateTime? get qaExpires =>
      isQaBuild ? parseQaExpiry(qaExpiresDefine) : null;

  /// [value] (`YYYY-MM-DD`) as a local date, or null when it is not a real
  /// date in that form.
  @meta.internal
  static DateTime? parseQaExpiry(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value.trim());
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final date = DateTime(year, month, day);
    // DateTime rolls 2027-02-30 over to March: refuse it.
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }
}
