/// How important a log record is, from the least to the most important.
///
/// A logger or a sink set to a level takes that level and every one after
/// it: a sink at [warning] gets warnings, errors and critical records.
///
/// New values may come in a minor release: give a `switch` over it a
/// default case.
enum DevLogLevel {
  /// Step-by-step detail, off unless asked for.
  verbose,

  /// What a developer needs while working on a feature.
  debug,

  /// A step worth knowing about: a screen opened, a payment sent.
  info,

  /// Something unexpected that the app recovered from.
  warning,

  /// Something failed.
  error,

  /// Something failed that the app cannot recover from.
  critical;

  /// Whether this level is [other] or more important.
  bool isAtLeast(DevLogLevel other) => index >= other.index;
}
