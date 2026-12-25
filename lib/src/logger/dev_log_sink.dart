import 'package:devscope/src/logger/dev_log_level.dart';
import 'package:devscope/src/logger/dev_log_record.dart';

/// Where `DevLogger` sends its records: the console, the panel's Logs tool,
/// a crash reporter, a backend.
///
/// A sink gets only masked records ([DevLogRecord]): masking happens once,
/// before any sink, so a sink cannot see what the app logged raw.
///
/// Extend it for an output of your own, or wrap a function in a
/// [DevCallbackSink]. [write] is called on the isolate that logged, in the
/// order the records were logged; it should return quickly and leave slow
/// work (a file, a request) to run after it. What it throws is caught and
/// reported once, in debug builds, and never reaches the code that logged;
/// an asynchronous failure it starts must be caught by the sink itself.
abstract class DevLogSink {
  /// A sink that takes records from [minLevel] up and, when
  /// [runsInRelease] is true, also in release builds.
  const DevLogSink({
    this.minLevel = DevLogLevel.verbose,
    this.runsInRelease = false,
  });

  /// The least important level this sink takes, on top of the logger's
  /// own levels (`DevLoggerConfig.minLevel` and `DevLoggerConfig.levels`).
  final DevLogLevel minLevel;

  /// Whether this sink gets records in release and profile builds.
  ///
  /// False by default: in those builds a sink must be opted in. With no
  /// such sink, every log call there returns at once.
  final bool runsInRelease;

  /// Takes one masked record.
  void write(DevLogRecord record);

  /// Sends what this sink holds back (a buffer, a batch); called by
  /// `DevLogger.flush()`. Does nothing by default.
  Future<void> flush() async {}
}

/// A sink that hands each masked record to [onRecord]: for a crash
/// reporter (Crashlytics, Sentry), a backend or a test.
///
/// ```dart
/// DevCallbackSink(
///   (record) => crashReporter.log(record.toString()),
///   minLevel: DevLogLevel.info,
///   runsInRelease: true,
/// )
/// ```
class DevCallbackSink extends DevLogSink {
  /// A sink calling [onRecord] for each record from [minLevel] up, and in
  /// release builds too when [runsInRelease] is true.
  const DevCallbackSink(this.onRecord, {super.minLevel, super.runsInRelease});

  /// Called with each masked record this sink takes.
  final void Function(DevLogRecord record) onRecord;

  @override
  void write(DevLogRecord record) => onRecord(record);
}
