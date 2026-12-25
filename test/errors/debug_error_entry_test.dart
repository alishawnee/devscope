import 'package:devscope/src/errors/debug_error_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';

void main() {
  group(
    'DebugErrorEntry.fromHistory keeps only the errors, newest first, masked',
    () {
      test(
        'should keep uncaught errors and logged errors and drop the rest',
        () {
          // Arrange
          final history = <TalkerData>[
            TalkerLog('opened home', logLevel: LogLevel.info),
            TalkerError(StateError('uncaught'), message: 'Uncaught Exception'),
            TalkerLog('balance failed', logLevel: LogLevel.error),
            TalkerLog(
              'HTTP error 500',
              logLevel: LogLevel.error,
              key: TalkerKey.httpError,
            ),
          ];

          // Act
          final entries = DebugErrorEntry.fromHistory(history);

          // Assert
          expect(entries.map((entry) => entry.kind), [
            'Logged error',
            'Uncaught error',
          ]);
        },
      );

      test('should mask a phone number in the message', () {
        // Arrange
        final history = <TalkerData>[
          TalkerLog(
            'lookup failed for +9647701234567',
            logLevel: LogLevel.critical,
          ),
        ];

        // Act
        final entries = DebugErrorEntry.fromHistory(history);

        // Assert
        expect(entries.single.kind, 'Critical');
        expect(entries.single.message, 'lookup failed for ****4567');
      });

      test('should mask a phone number in the stack trace', () {
        // Arrange
        final history = <TalkerData>[
          TalkerLog(
            'lookup failed',
            logLevel: LogLevel.error,
            stackTrace: StackTrace.fromString('#0 lookup +9647701234567'),
          ),
        ];

        // Act
        final entry = DebugErrorEntry.fromHistory(history).single;

        // Assert
        expect(entry.stackTraceText, '#0 lookup ****4567');
        expect(entry.toCopyText(), isNot(contains('9647701234567')));
      });

      test('should keep only the start of a very long message', () {
        // Arrange
        final history = <TalkerData>[
          TalkerLog('word ' * 100000, logLevel: LogLevel.error),
        ];

        // Act
        final entry = DebugErrorEntry.fromHistory(history).single;

        // Assert
        expect(entry.message.length, lessThan(5000));
        expect(entry.message, contains('truncated'));
      });

      test('should mask a line once when given a cache', () {
        // Arrange
        final cache = Expando<DebugErrorEntry>();
        final history = <TalkerData>[
          TalkerLog('balance failed', logLevel: LogLevel.error),
        ];
        final first = DebugErrorEntry.fromHistory(history, cache: cache).single;
        history.add(TalkerLog('card failed', logLevel: LogLevel.error));

        // Act
        final entries = DebugErrorEntry.fromHistory(history, cache: cache);

        // Assert
        expect(entries, hasLength(2));
        expect(entries.last, same(first));
      });

      test('should copy the kind, message and exception as text', () {
        // Arrange
        final entry = DebugErrorEntry(
          kind: 'Logged error',
          message: 'balance failed',
          time: DateTime(2026, 12, 8, 10),
          exceptionText: 'StateError: no account',
        );

        // Act
        final copyText = entry.toCopyText();

        // Assert
        expect(copyText, contains('[Logged error]'));
        expect(copyText, contains('balance failed'));
        expect(copyText, contains('StateError: no account'));
      });
    },
  );
}
