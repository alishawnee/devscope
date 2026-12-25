import 'package:devscope/src/kit/debug_kit.dart';
import 'package:flutter/foundation.dart';

/// Why a QA build's expiry does not let the panel run.
enum DebugQaExpiry {
  /// Not a QA build: no expiry applies.
  notQaBuild,

  /// The expiry is today or later, and within the allowed days.
  valid,

  /// `DEVSCOPE_QA_EXPIRES` was not given.
  missing,

  /// `DEVSCOPE_QA_EXPIRES` is not a real `YYYY-MM-DD` date.
  invalid,

  /// The expiry day is over.
  expired,

  /// The expiry is further ahead than `DEVSCOPE_QA_MAX_DAYS` allows.
  tooFarAhead,
}

/// [DebugKit.isQaBuild] and its expiry as the kit reads them at run time,
/// with overrides for tests (the constants cannot change under
/// `flutter test`, where `kDebugMode` is true).
///
/// The overrides can only add a QA build's restrictions to a debug build,
/// never turn the kit on: a test that sets [isQaBuildOverride] runs the
/// kit as a QA build would.
abstract final class DebugQaBuild {
  /// Set to true to run as a QA build; for tests.
  @visibleForTesting
  static bool? isQaBuildOverride;

  /// The raw `DEVSCOPE_QA_EXPIRES` to use instead of the define; for
  /// tests.
  @visibleForTesting
  static String? expiresOverride;

  /// The raw `DEVSCOPE_QA_MAX_DAYS` to use instead of the define; for
  /// tests.
  @visibleForTesting
  static int? maxDaysOverride;

  /// The clock; for tests.
  @visibleForTesting
  static DateTime Function()? clockOverride;

  /// The hard ceiling on `DEVSCOPE_QA_MAX_DAYS`.
  static const int maxDaysCeiling = 90;

  /// Whether the kit runs as a QA build.
  static bool get isQaBuild =>
      DebugKit.isQaBuild || (isQaBuildOverride ?? false);

  static DateTime now() => (clockOverride ?? DateTime.now)();

  static String get _rawExpires => expiresOverride ?? DebugKit.qaExpiresDefine;

  /// How many days ahead the expiry may be: the define, 1 to
  /// [maxDaysCeiling].
  static int get maxDays =>
      (maxDaysOverride ?? DebugKit.qaMaxDaysDefine).clamp(1, maxDaysCeiling);

  /// The last day the QA build works, or null (not a QA build, or no valid
  /// date).
  static DateTime? get expires =>
      isQaBuild ? DebugKit.parseQaExpiry(_rawExpires) : null;

  /// The expiry's state now.
  static DebugQaExpiry get expiry {
    if (!isQaBuild) return DebugQaExpiry.notQaBuild;
    final raw = _rawExpires;
    if (raw.trim().isEmpty) return DebugQaExpiry.missing;
    final date = DebugKit.parseQaExpiry(raw);
    if (date == null) return DebugQaExpiry.invalid;
    final today = now();
    // Whole days, counted on UTC dates so a daylight saving change does not
    // make a day 23 hours long.
    final daysLeft = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    if (daysLeft < 0) return DebugQaExpiry.expired;
    if (daysLeft > maxDays) return DebugQaExpiry.tooFarAhead;
    return DebugQaExpiry.valid;
  }

  /// Why the expiry stops the panel, for the log and the refusal page;
  /// null when it does not.
  static String? get expiryProblem => switch (expiry) {
    DebugQaExpiry.notQaBuild || DebugQaExpiry.valid => null,
    DebugQaExpiry.missing =>
      'this QA build has no expiry date: build it with '
          '--dart-define=${DebugKit.qaExpiresFlag}=YYYY-MM-DD',
    DebugQaExpiry.invalid =>
      'this QA build\'s expiry "$_rawExpires" is not a YYYY-MM-DD date',
    DebugQaExpiry.expired =>
      'this QA build expired on ${formatDate(expires!)}: install a newer '
          'one',
    DebugQaExpiry.tooFarAhead =>
      'this QA build\'s expiry ${formatDate(expires!)} is more than '
          '$maxDays days ahead (${DebugKit.qaMaxDaysFlag})',
  };

  /// [date] as `YYYY-MM-DD`.
  static String formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  /// The badge text: `QA BUILD · expires 2027-01-31`.
  static String get badgeText {
    final date = expires;
    return date == null ? 'QA BUILD' : 'QA BUILD · expires ${formatDate(date)}';
  }

  /// Drops the overrides; for tests.
  @visibleForTesting
  static void resetOverrides() {
    isQaBuildOverride = null;
    expiresOverride = null;
    maxDaysOverride = null;
    clockOverride = null;
  }
}
