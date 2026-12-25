/// The kit's logger alone, for code that logs without the debug panel's
/// API: `DevLogger`, its settings, its sinks and the masking it uses.
///
/// ```dart
/// import 'package:devscope/dev_logger.dart';
///
/// const log = DevLogger('payments');
///
/// void addCard(String number) {
///   log.info('Card added', fields: {'cardNumber': number});
/// }
/// ```
///
/// Every record is masked before any output sees it. In release and profile
/// builds nothing is logged unless a sink opts in with
/// `DevLogSink.runsInRelease`; see `DevLoggerConfig`. The same types are
/// exported by `package:devscope/devscope.dart`.
library;

export 'src/logger/dev_console_sink.dart';
export 'src/logger/dev_http_log_tags.dart';
export 'src/logger/dev_log_colors.dart';
export 'src/logger/dev_log_level.dart';
export 'src/logger/dev_log_record.dart';
export 'src/logger/dev_log_sink.dart';
export 'src/logger/dev_logger.dart';
export 'src/logger/dev_logger_config.dart';
export 'src/logger/dev_panel_sink.dart';
export 'src/redaction/sensitive_data_redactor.dart';
