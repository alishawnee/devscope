import 'package:devscope/devscope.dart';
import 'package:flutter_test/flutter_test.dart';

const DevLogger _network = DevLogger('network');

/// An object whose `toString` fails, as a broken model's can.
class _Unprintable {
  @override
  String toString() => throw StateError('no text');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late Talker talker;

  /// Configures the kit with a quiet Talker, [logger] and the app's own
  /// [secretKeys].
  void configureKit(
    DevLoggerConfig logger, {
    Set<String> secretKeys = const {},
  }) {
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DevScope.configure(
      DevScopeConfig(
        talker: talker,
        opensOnShake: false,
        logger: logger,
        redaction: DebugKitRedactionRules(extraSecretKeys: secretKeys),
      ),
    );
  }

  List<String?> messages() => [for (final line in talker.history) line.message];

  setUp(() {
    now = DateTime.utc(2026, 12, 22, 9);
    DevLogger.clockOverride = () => now;
  });

  tearDown(() {
    DevLogger.clockOverride = null;
    DevScope.reset();
  });

  group('the Logs tool shows what the logger held back', () {
    test('should show a repeat count once the window has passed', () {
      // Arrange
      configureKit(const DevLoggerConfig(dedupeWindow: Duration(seconds: 1)));

      // Act
      for (var attempt = 0; attempt < 3; attempt++) {
        _network.warning('Retrying');
      }
      now = now.add(const Duration(seconds: 2));
      _network.warning('Gave up');

      // Assert
      expect(messages(), [
        'Retrying',
        'Retrying (repeated 2 more times)',
        'Gave up',
      ]);
      expect(talker.history.map((line) => line.title), everyElement('network'));
    });

    test('should show how many records the rate limit dropped', () {
      // Arrange
      configureKit(const DevLoggerConfig(maxRecordsPerSecond: 2));

      // Act
      for (var index = 0; index < 5; index++) {
        _network.info('Polling $index');
      }
      now = now.add(const Duration(seconds: 1));
      _network.info('Polling again');

      // Assert
      expect(messages(), [
        'Polling 0',
        'Polling 1',
        '3 log records dropped: over 2 per second',
        'Polling again',
      ]);
      final dropped = talker.history[2];
      expect(dropped.title, 'dev_logger');
      expect(dropped.logLevel, LogLevel.warning);
    });
  });

  group('the Logs tool masks with the app rules', () {
    test('should mask a field named in the kit redaction rules', () {
      // Arrange
      configureKit(const DevLoggerConfig(), secretKeys: const {'kyc_ref'});

      // Act
      _network.info('Checked', fields: {'kycRef': 'KYC-99-ALPHA'});

      // Assert
      final line = talker.history.single.message;
      expect(line, contains('(redacted)'));
      expect(line, isNot(contains('KYC-99')));
    });
  });

  group('the logger survives objects that cannot be printed', () {
    test('should log a message, error and fields that fail toString', () {
      // Arrange
      final records = <DevLogRecord>[];
      final sinks = [DevCallbackSink(records.add)];
      DevLogger.configure(DevLoggerConfig(sinks: sinks));

      // Act
      final fields = {'item': _Unprintable()};
      _network.error(_Unprintable(), error: _Unprintable(), fields: fields);

      // Assert
      final record = records.single;
      expect(record.maskedMessage, '(log message failed: StateError)');
      expect(record.maskedError, '(_Unprintable.toString failed)');
      // The redactor never throws on a value: the field keeps its key
      // and shows a marker instead of its value.
      expect(record.maskedFields, {'item': '(_Unprintable.toString failed)'});
    });
  });
}
