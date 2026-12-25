import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart' show TalkerKey;

const DevLogger _payments = DevLogger('payments');

/// Configures the kit with a quiet Talker and returns it.
Talker _configureKit({DevLoggerConfig? logger}) {
  final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  DevScope.configure(DevScopeConfig(talker: talker, logger: logger));
  return talker;
}

/// Captures what `debugPrint` prints until the test ends.
List<String?> _capturePrints() {
  final printed = <String?>[];
  final original = debugPrint;
  debugPrint = (message, {wrapWidth}) => printed.add(message);
  addTearDown(() => debugPrint = original);
  return printed;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DevLogger.isReleaseOverride = null;
    DevLogger.clockOverride = null;
    DevScope.reset();
  });

  group('DevPanelSink shows records in the Logs tool', () {
    test('should be the default sink while the panel is on', () {
      // Arrange
      const config = DevLoggerConfig();

      // Act
      final sinks = config.sinks;

      // Assert
      expect(sinks.single, isA<DevPanelSink>());
    });

    test('should write masked lines titled by the tag', () {
      // Arrange
      final talker = _configureKit();

      // Act
      _payments.info('Card added', fields: {'pin': '1234'});

      // Assert
      final line = talker.history.single;
      expect(line.title, 'payments');
      expect(line.key, TalkerKey.info);
      expect(line.logLevel, LogLevel.info);
      expect(line.message, startsWith('Card added'));
      expect(line.message, isNot(contains('1234')));
    });

    test('should map every level to its Talker level', () {
      // Arrange
      final talker = _configureKit(
        logger: const DevLoggerConfig(minLevel: DevLogLevel.verbose),
      );

      // Act
      for (final level in DevLogLevel.values) {
        _payments.log(level, 'line');
      }

      // Assert
      final levels = talker.history.map((line) => line.logLevel);
      expect(levels, [
        LogLevel.verbose,
        LogLevel.debug,
        LogLevel.info,
        LogLevel.warning,
        LogLevel.error,
        LogLevel.critical,
      ]);
    });

    test('should mask the error and stack trace it writes', () {
      // Arrange
      final talker = _configureKit();

      // Act
      _payments.error(
        'Payment failed',
        error: StateError('password=hunter2'),
        stackTrace: StackTrace.fromString('#0 pay (user@example.com)'),
      );

      // Assert
      final line = talker.history.single;
      expect(line.message, contains('Payment failed'));
      expect(line.message, isNot(contains('hunter2')));
      expect('${line.stackTrace}', isNot(contains('user@')));
    });

    test('should title a root line by its level', () {
      // Arrange
      final talker = _configureKit();

      // Act
      DevLogger.root.warning('Low memory');

      // Assert
      expect(talker.history.single.title, 'warning');
    });

    test('should give an HTTP request the request key and title', () {
      // Arrange
      final talker = _configureKit();

      // Act
      const DevLogger(DevHttpLogTags.request).info('POST /v1/orders');

      // Assert
      final line = talker.history.single;
      expect(line.key, TalkerKey.httpRequest);
      expect(line.title, TalkerKey.httpRequest);
    });

    test('should give an HTTP response the response key', () {
      // Arrange
      final talker = _configureKit();

      // Act
      const DevLogger(DevHttpLogTags.response).info('200 /v1/orders');

      // Assert
      expect(talker.history.single.key, TalkerKey.httpResponse);
    });

    test('should give a failed HTTP call the error key', () {
      // Arrange
      final talker = _configureKit();

      // Act
      const DevLogger(DevHttpLogTags.error).error('500 /v1/orders');

      // Assert
      expect(talker.history.single.key, TalkerKey.httpError);
    });

    test('should write nothing while the panel is off', () {
      // Arrange
      final talker = _configureKit();
      DebugKitRuntime.isEnabledOverride = false;

      // Act
      _payments.info('Card added');

      // Assert
      expect(talker.history, isEmpty);
      expect(DevScope.talker.history, isEmpty);
    });

    test('should write nothing in release builds', () {
      // Arrange
      final talker = _configureKit();
      DevLogger.isReleaseOverride = true;

      // Act
      _payments.critical('Card added');

      // Assert
      expect(talker.history, isEmpty);
    });
  });

  group('DevScopeConfig.logger configures the logger', () {
    test('should set the logger with the kit', () {
      // Arrange
      const logger = DevLoggerConfig(minLevel: DevLogLevel.error);

      // Act
      final talker = _configureKit(logger: logger);
      _payments.warning('warning line');

      // Assert
      expect(DevLogger.config, same(logger));
      expect(talker.history, isEmpty);
    });

    test('should leave the logger as it is without one', () {
      // Arrange
      const logger = DevLoggerConfig(minLevel: DevLogLevel.error);
      DevLogger.configure(logger);

      // Act
      _configureKit();

      // Assert
      expect(DevLogger.config, same(logger));
    });

    test('should be back to its defaults after DevScope.reset', () {
      // Arrange
      _configureKit(logger: const DevLoggerConfig(minLevel: DevLogLevel.error));

      // Act
      DevScope.reset();

      // Assert
      expect(DevLogger.config.minLevel, DevLogLevel.debug);
      expect(DevLogger.config.sinks.single, isA<DevPanelSink>());
    });
  });

  group('DevConsoleSink prints masked records', () {
    test('should print the level, time, tag, message and fields', () {
      // Arrange
      final printed = _capturePrints();
      DevLogger.clockOverride = () => DateTime(2026, 1, 1, 12, 4, 31, 250);
      DevLogger.configure(
        const DevLoggerConfig(sinks: [DevConsoleSink(usesColors: false)]),
      );

      // Act
      _payments.info('Card added', fields: {'amount': 25, 'pin': '1234'});

      // Assert
      const expected =
          '[INFO] 12:04:31.250 payments: Card added '
          '{"amount":25,"pin":"(redacted)"}';
      expect(printed.single, expected);
    });

    test('should colour the level when asked', () {
      // Arrange
      final printed = _capturePrints();
      DevLogger.configure(
        const DevLoggerConfig(sinks: [DevConsoleSink(usesColors: true)]),
      );

      // Act
      _payments.error('Payment failed');

      // Assert
      expect(printed.single, startsWith('\x1B[31m[ERROR]\x1B[0m '));
    });

    test('should colour an HTTP request pink when asked', () {
      // Arrange
      final printed = _capturePrints();
      DevLogger.configure(
        const DevLoggerConfig(sinks: [DevConsoleSink(usesColors: true)]),
      );

      // Act
      const DevLogger(DevHttpLogTags.request).info('POST /v1/orders');

      // Assert
      expect(printed.single, startsWith('\x1B[38;5;219m[INFO]\x1B[0m '));
    });

    test('should indent the fields when asked', () {
      // Arrange
      final printed = _capturePrints();
      DevLogger.configure(
        const DevLoggerConfig(
          sinks: [DevConsoleSink(usesColors: false, prettyFields: true)],
        ),
      );

      // Act
      _payments.info('Card added', fields: {'amount': 25});

      // Assert
      expect(printed.single, endsWith('Card added {\n  "amount": 25\n}'));
    });

    test('should print nothing in release builds unless it runs there', () {
      // Arrange
      final printed = _capturePrints();
      DevLogger.isReleaseOverride = true;
      DevLogger.configure(
        const DevLoggerConfig(
          sinks: [
            DevConsoleSink(usesColors: false),
            DevConsoleSink(usesColors: false, runsInRelease: true),
          ],
        ),
      );

      // Act
      _payments.error('Payment failed');

      // Assert
      expect(printed, hasLength(1));
    });
  });

  group('DevCallbackSink hands records to the app', () {
    test('should call back with each masked record', () {
      // Arrange
      final time = DateTime(2026, 1, 1, 12);
      DevLogger.clockOverride = () => time;
      final records = <DevLogRecord>[];
      DevLogger.configure(
        DevLoggerConfig(sinks: [DevCallbackSink(records.add)]),
      );

      // Act
      _payments.warning('Retrying', fields: {'token': 'abc'});

      // Assert
      final record = records.single;
      expect(record.time, time);
      expect(record.level, DevLogLevel.warning);
      expect(record.tag, 'payments');
      expect(record.maskedFields, {'token': SensitiveDataRedactor.redacted});
      expect(record.toJson()['message'], 'Retrying');
      expect(record.toStackTrace(), isNull);
    });
  });
}
