import 'package:devscope/dev_logger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const DevLogger _payments = DevLogger('payments');

/// Configures the logger with one callback sink and returns what it gets.
List<DevLogRecord> _recordsWith({
  DevLogLevel? minLevel,
  Map<String, DevLogLevel> levels = const {},
  Set<String> enabledTags = const {},
  Set<String> disabledTags = const {},
  Duration? dedupeWindow,
  int? maxRecordsPerSecond,
  bool includeCallerTag = false,
}) {
  final records = <DevLogRecord>[];
  DevLogger.configure(
    DevLoggerConfig(
      minLevel: minLevel,
      levels: levels,
      enabledTags: enabledTags,
      disabledTags: disabledTags,
      sinks: [DevCallbackSink(records.add)],
      dedupeWindow: dedupeWindow,
      maxRecordsPerSecond: maxRecordsPerSecond,
      includeCallerTag: includeCallerTag,
    ),
  );
  return records;
}

List<String> _messages(List<DevLogRecord> records) => [
  for (final record in records) record.maskedMessage,
];

/// Captures what `debugPrint` prints until the test ends.
List<String?> _capturePrints() {
  final printed = <String?>[];
  final original = debugPrint;
  debugPrint = (message, {wrapWidth}) => printed.add(message);
  addTearDown(() => debugPrint = original);
  return printed;
}

void main() {
  tearDown(() {
    DevLogger.isReleaseOverride = null;
    DevLogger.clockOverride = null;
    DevLogger.reset();
  });

  group('DevLogger filters records by level', () {
    test('should drop records below minLevel', () {
      // Arrange
      final records = _recordsWith(minLevel: DevLogLevel.info);

      // Act
      _payments.debug('debug line');
      _payments.info('info line');
      _payments.error('error line');

      // Assert
      expect(_messages(records), ['info line', 'error line']);
    });

    test('should log from debug up by default in debug builds', () {
      // Arrange
      final records = _recordsWith();

      // Act
      _payments.verbose('verbose line');
      _payments.debug('debug line');

      // Assert
      expect(DevLoggerConfig.defaultMinLevel, DevLogLevel.debug);
      expect(_messages(records), ['debug line']);
    });

    test('should send a sink only the levels from its own minLevel', () {
      // Arrange
      final errors = <DevLogRecord>[];
      DevLogger.configure(
        DevLoggerConfig(
          sinks: [DevCallbackSink(errors.add, minLevel: DevLogLevel.error)],
        ),
      );

      // Act
      _payments.warning('warning line');
      _payments.critical('critical line');

      // Assert
      expect(_messages(errors), ['critical line']);
    });

    test('should tell whether a level would be logged', () {
      // Arrange
      _recordsWith(minLevel: DevLogLevel.warning);

      // Act
      final isInfoLogged = _payments.isEnabledFor(DevLogLevel.info);
      final isErrorLogged = _payments.isEnabledFor(DevLogLevel.error);

      // Assert
      expect(isInfoLogged, isFalse);
      expect(isErrorLogged, isTrue);
    });
  });

  group('DevLogger applies per-tag levels', () {
    test('should apply a tag level to the tags below it', () {
      // Arrange
      final records = _recordsWith(levels: {'network': DevLogLevel.warning});
      const http = DevLogger('network.http');
      const networking = DevLogger('networking');

      // Act
      http.info('http info');
      http.warning('http warning');
      networking.info('networking info');

      // Assert
      expect(_messages(records), ['http warning', 'networking info']);
    });

    test('should apply the longest matching tag', () {
      // Arrange
      final records = _recordsWith(
        levels: {
          'network': DevLogLevel.error,
          'network.http': DevLogLevel.info,
        },
      );

      // Act
      const DevLogger('network.http.retry').info('retry info');
      const DevLogger('network.socket').info('socket info');

      // Assert
      expect(_messages(records), ['retry info']);
    });
  });

  group('DevLogger filters records by tag', () {
    test('should log only the enabled tags and those below them', () {
      // Arrange
      final records = _recordsWith(enabledTags: {'payments'});

      // Act
      _payments.child('card').info('card line');
      const DevLogger('auth').info('auth line');
      DevLogger.root.info('root line');

      // Assert
      expect(_messages(records), ['card line']);
    });

    test('should never log a disabled tag', () {
      // Arrange
      final records = _recordsWith(
        enabledTags: {'payments'},
        disabledTags: {'payments.card'},
        levels: {'payments.card': DevLogLevel.verbose},
      );

      // Act
      _payments.child('card').error('card line');
      _payments.info('payments line');

      // Assert
      expect(_messages(records), ['payments line']);
    });
  });

  group('DevLogger builds a message function only when it logs', () {
    test('should not call the function of a filtered record', () {
      // Arrange
      final records = _recordsWith(minLevel: DevLogLevel.info);
      var calls = 0;
      String message() {
        calls++;
        return 'built line';
      }

      // Act
      _payments.debug(message);
      final callsWhenFiltered = calls;
      _payments.info(message);

      // Assert
      expect(callsWhenFiltered, 0);
      expect(calls, 1);
      expect(_messages(records), ['built line']);
    });

    test('should log a failing function by its error type', () {
      // Arrange
      final records = _recordsWith();

      // Act
      _payments.info(() => throw StateError('token=abc'));

      // Assert
      final message = records.single.maskedMessage;
      expect(message, '(log message failed: StateError)');
    });
  });

  group('DevLogger masks every record before any sink', () {
    test('should mask the message, error, stack trace and tag', () {
      // Arrange
      final records = _recordsWith();

      // Act
      const DevLogger('user@example.com').error(
        'Authorization: Bearer abc.def.ghi',
        error: StateError('password=hunter2'),
        stackTrace: StackTrace.fromString('#0 send (user@example.com)'),
      );

      // Assert
      final record = records.single;
      expect(record.maskedMessage, isNot(contains('abc.def.ghi')));
      expect(record.maskedError, isNot(contains('hunter2')));
      expect(record.errorType, 'StateError');
      expect(record.maskedStackTrace, isNot(contains('user@')));
      expect(record.tag, isNot(contains('user@')));
    });

    test('should mask fields by name and by value, nested ones too', () {
      // Arrange
      final records = _recordsWith();

      // Act
      _payments.info(
        'Card added',
        fields: {
          'pin': '1234',
          'note': 'sent to +9647701234567',
          'card': {'token': 'xyz'},
          'amount': 25,
        },
      );

      // Assert
      final fields = records.single.maskedFields;
      expect(fields['pin'], SensitiveDataRedactor.redacted);
      expect('${fields['note']}', isNot(contains('7701234567')));
      expect(fields['card'], {'token': SensitiveDataRedactor.redacted});
      expect(fields['amount'], 25);
    });

    test('should keep only the masked start of a long message', () {
      // Arrange
      final records = _recordsWith();
      final longMessage = 'a' * (SensitiveDataRedactor.maxTextChars + 1);

      // Act
      _payments.info(longMessage);

      // Assert
      final message = records.single.maskedMessage;
      expect(message, contains(SensitiveDataRedactor.truncatedMarker));
      expect(message.length, lessThan(longMessage.length));
    });

    test('should give an error without a stack trace its own', () {
      // Arrange
      final records = _recordsWith();
      final error = ArgumentError('pin=1234');

      // Act
      try {
        throw error;
      } on ArgumentError catch (thrown) {
        _payments.error('Validation failed', error: thrown);
      }

      // Assert
      expect(records.single.maskedStackTrace, isNotNull);
      expect(records.single.maskedError, isNot(contains('1234')));
    });

    test('should hand sinks records that cannot be changed', () {
      // Arrange
      final records = _recordsWith();
      _payments.info('Card added', fields: {'amount': 25});

      // Act
      void change() => records.single.maskedFields['amount'] = 0;

      // Assert
      expect(change, throwsUnsupportedError);
    });
  });

  group('DevLogger in release builds', () {
    test('should send records only to sinks that run in release', () {
      // Arrange
      DevLogger.isReleaseOverride = true;
      final debugOnly = <DevLogRecord>[];
      final inRelease = <DevLogRecord>[];
      DevLogger.configure(
        DevLoggerConfig(
          sinks: [
            DevCallbackSink(debugOnly.add),
            DevCallbackSink(inRelease.add, runsInRelease: true),
          ],
        ),
      );

      // Act
      _payments.error('error line');

      // Assert
      expect(debugOnly, isEmpty);
      expect(_messages(inRelease), ['error line']);
    });

    test('should log from warning up by default', () {
      // Arrange
      DevLogger.isReleaseOverride = true;
      final records = <DevLogRecord>[];
      final sink = DevCallbackSink(records.add, runsInRelease: true);
      DevLogger.configure(DevLoggerConfig(sinks: [sink]));

      // Act
      _payments.info('info line');
      _payments.warning('warning line');

      // Assert
      expect(DevLoggerConfig.defaultMinLevel, DevLogLevel.warning);
      expect(_messages(records), ['warning line']);
    });

    test('should build nothing with the default sinks', () {
      // Arrange
      DevLogger.isReleaseOverride = true;
      var calls = 0;
      String message() {
        calls++;
        return 'built line';
      }

      // Act
      _payments.critical(message);

      // Assert
      expect(calls, 0);
      expect(_payments.isEnabledFor(DevLogLevel.critical), isFalse);
    });

    test('should never run the panel sink', () {
      // Arrange
      const sink = DevPanelSink();

      // Act
      final runsInRelease = sink.runsInRelease;

      // Assert
      expect(runsInRelease, isFalse);
    });
  });

  group('DevLogger collapses repeated records', () {
    test('should send the repeat count once the window has passed', () {
      // Arrange
      var now = DateTime(2026, 1, 1, 12);
      DevLogger.clockOverride = () => now;
      final records = _recordsWith(dedupeWindow: const Duration(seconds: 5));

      // Act
      _payments.info('same line');
      _payments.info('same line');
      _payments.info('same line');
      final countInWindow = records.length;
      now = now.add(const Duration(seconds: 6));
      _payments.info('other line');

      // Assert
      expect(countInWindow, 1);
      expect(_messages(records), ['same line', 'same line', 'other line']);
      expect(records[1].repeats, 2);
      expect(records[1].toText(), contains('(repeated 2 more times)'));
    });

    test('should keep records of other levels apart', () {
      // Arrange
      final records = _recordsWith(dedupeWindow: const Duration(minutes: 1));

      // Act
      _payments.info('same line');
      _payments.warning('same line');

      // Assert
      expect(records, hasLength(2));
    });

    test('should send the repeat count on flush', () async {
      // Arrange
      final records = _recordsWith(dedupeWindow: const Duration(minutes: 1));
      _payments.info('same line');
      _payments.info('same line');

      // Act
      await DevLogger.flush();

      // Assert
      expect(records, hasLength(2));
      expect(records.last.repeats, 1);
    });

    test('should never hold back a record with an error', () {
      // Arrange
      final records = _recordsWith(dedupeWindow: const Duration(minutes: 1));

      // Act
      _payments.error('Payment failed', error: StateError('declined'));
      _payments.error('Payment failed', error: StateError('timeout'));

      // Assert
      expect(records, hasLength(2));
      expect(records.last.maskedError, contains('timeout'));
    });
  });

  group('DevLogger limits records per second', () {
    test('should drop the excess and report it once', () {
      // Arrange
      var now = DateTime(2026, 1, 1, 12);
      DevLogger.clockOverride = () => now;
      final records = _recordsWith(maxRecordsPerSecond: 2);

      // Act
      for (var index = 0; index < 5; index++) {
        _payments.info('line $index');
      }
      final countInSecond = records.length;
      now = now.add(const Duration(seconds: 1));
      _payments.info('next line');

      // Assert
      expect(countInSecond, 2);
      expect(records, hasLength(4));
      final report = records[2];
      expect(report.level, DevLogLevel.warning);
      expect(report.tag, 'dev_logger');
      expect(report.maskedMessage, startsWith('3 log records dropped'));
      expect(records.last.maskedMessage, 'next line');
    });

    test('should send an error while the rate is spent', () {
      // Arrange
      final now = DateTime(2026, 1, 1, 12);
      DevLogger.clockOverride = () => now;
      final records = _recordsWith(maxRecordsPerSecond: 1);
      _payments.info('first line');
      _payments.info('dropped line');

      // Act
      _payments.error('error line');
      _payments.critical('critical line');

      // Assert
      expect(_messages(records), ['first line', 'error line', 'critical line']);
    });

    test('should not build a record over the rate', () {
      // Arrange
      final now = DateTime(2026, 1, 1, 12);
      DevLogger.clockOverride = () => now;
      _recordsWith(maxRecordsPerSecond: 1);
      var calls = 0;
      String message() {
        calls++;
        return 'built line';
      }

      // Act
      _payments.info(message);
      _payments.info(message);

      // Assert
      expect(calls, 1);
    });
  });

  group('DevLogger never throws into the caller', () {
    test('should keep sending to the other sinks', () {
      // Arrange
      final printed = _capturePrints();
      final records = <DevLogRecord>[];
      DevLogger.configure(
        DevLoggerConfig(
          sinks: [
            DevCallbackSink((_) => throw StateError('pin=1234')),
            DevCallbackSink(records.add),
          ],
        ),
      );

      // Act
      _payments.info('first line');
      _payments.info('second line');

      // Assert
      expect(_messages(records), ['first line', 'second line']);
      expect(printed, hasLength(1));
      expect(printed.single, contains('StateError'));
      expect(printed.single, isNot(contains('1234')));
    });

    test('should ignore a record a sink logs while it writes', () {
      // Arrange
      var writes = 0;
      final sink = DevCallbackSink((_) {
        writes++;
        _payments.info('logged by the sink');
      });
      DevLogger.configure(DevLoggerConfig(sinks: [sink]));

      // Act
      _payments.info('first line');

      // Assert
      expect(writes, 1);
    });

    test('should apply a configure made by a sink after the send', () {
      // Arrange
      final later = <DevLogRecord>[];
      final next = DevLoggerConfig(sinks: [DevCallbackSink(later.add)]);
      final sink = DevCallbackSink((_) => DevLogger.configure(next));
      DevLogger.configure(DevLoggerConfig(sinks: [sink]));

      // Act
      _payments.info('first line');
      final isConfiguredAfterSend = identical(DevLogger.config, next);
      _payments.info('second line');

      // Assert
      expect(isConfiguredAfterSend, isTrue);
      expect(_messages(later), ['second line']);
    });

    test('should send held counts before a configure made by a sink', () {
      // Arrange
      final records = <DevLogRecord>[];
      void onRecord(DevLogRecord record) {
        records.add(record);
        if (record.maskedMessage == 'switch') {
          DevLogger.configure(const DevLoggerConfig(sinks: []));
        }
      }

      DevLogger.configure(
        DevLoggerConfig(
          sinks: [DevCallbackSink(onRecord)],
          dedupeWindow: const Duration(minutes: 1),
        ),
      );
      _payments.info('same line');
      _payments.info('same line');

      // Act
      _payments.info('switch');

      // Assert
      expect(records.last.repeats, 1);
      expect(DevLogger.config.dedupeWindow, isNull);
    });

    test('should flush every sink', () async {
      // Arrange
      final sink = _FlushCountingSink();
      DevLogger.configure(DevLoggerConfig(sinks: [sink]));

      // Act
      await DevLogger.flush();

      // Assert
      expect(sink.flushes, 1);
    });
  });

  group('DevLogger tags', () {
    test('should join a child tag to its parent with a dot', () {
      // Arrange
      final records = _recordsWith();

      // Act
      final card = _payments.child('card');
      card.info('card line');

      // Assert
      expect(card.tag, 'payments.card');
      expect(DevLogger.root.child('auth').tag, 'auth');
      expect(records.single.tag, 'payments.card');
    });

    test('should name the calling line when asked', () {
      // Arrange
      final records = _recordsWith(includeCallerTag: true);

      // Act
      _payments.info('card line');

      // Assert
      expect(records.single.caller, contains('dev_logger_test.dart'));
    });

    test('should give no caller for a trace without locations', () {
      // Arrange
      final trace = StackTrace.fromString(
        '*** *** ***\npid: 1, tid: 2\n#00 abs 0000000000001234 virt 0000',
      );

      // Act
      final caller = DevLogger.callerIn(trace);

      // Assert
      expect(caller, isNull);
    });

    test('should skip the logger frames of a trace', () {
      // Arrange
      const frames =
          '#0 log (package:devscope/src/logger/dev_logger.dart:9:5)\n'
          '#1 pay (package:app/pay.dart:12:3)';

      // Act
      final caller = DevLogger.callerIn(StackTrace.fromString(frames));

      // Assert
      expect(caller, 'package:app/pay.dart:12:3');
    });

    test('should number records in the order they are sent', () {
      // Arrange
      final records = _recordsWith();

      // Act
      _payments.info('first line');
      _payments.info('second line');

      // Assert
      expect(records.map((record) => record.sequence), [1, 2]);
    });
  });
}

/// A sink that counts its flushes.
class _FlushCountingSink extends DevLogSink {
  int flushes = 0;

  @override
  void write(DevLogRecord record) {}

  @override
  Future<void> flush() async {
    flushes++;
  }
}
