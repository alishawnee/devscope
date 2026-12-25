import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:flutter_test/flutter_test.dart';

DebugNetworkCall _call(int id) => DebugNetworkCall(
  id: id,
  method: 'GET',
  url: 'https://api.example.com/v1/$id',
  requestHeaders: const {},
  requestBody: null,
  startedAt: DateTime(2026, 12, 14),
);

void main() {
  group('the network log keeps the last calls, newest first', () {
    test('should drop the oldest call once full', () {
      // Arrange
      final log = DebugNetworkLog(capacity: 2);

      // Act
      for (final id in [1, 2, 3]) {
        log.recordStarted(_call(id));
      }

      // Assert
      expect(log.calls.map((call) => call.id), [3, 2]);
      expect(log.callById(1), isNull);
      expect(log.callById(3)?.id, 3);
    });

    test('should complete a call in place', () {
      // Arrange
      final log = DebugNetworkLog(capacity: 5);
      for (final id in [1, 2, 3]) {
        log.recordStarted(_call(id));
      }

      // Act
      log.recordCompleted(
        _call(1).completedWith(statusCode: 200, duration: Duration.zero),
      );

      // Assert
      expect(log.calls.map((call) => call.id), [3, 2, 1]);
      expect(log.calls.last.statusCode, 200);
      expect(log.callById(1)?.statusCode, 200);
    });

    test('should ignore a call completed after it was dropped', () {
      // Arrange
      final log = DebugNetworkLog(capacity: 1)
        ..recordStarted(_call(1))
        ..recordStarted(_call(2));
      var notificationCount = 0;
      log.addListener(() => notificationCount++);

      // Act
      log.recordCompleted(
        _call(1).completedWith(statusCode: 200, duration: Duration.zero),
      );

      // Assert
      expect(log.calls.map((call) => call.id), [2]);
      expect(notificationCount, 0);
    });

    test('should give the same list until the log changes', () {
      // Arrange
      final log = DebugNetworkLog()..recordStarted(_call(1));
      final firstRead = log.calls;

      // Act
      final secondRead = log.calls;
      log.recordStarted(_call(2));
      final readAfterChange = log.calls;

      // Assert
      expect(secondRead, same(firstRead));
      expect(readAfterChange, isNot(same(firstRead)));
      expect(readAfterChange.map((call) => call.id), [2, 1]);
    });

    test('should give a list the caller cannot change', () {
      // Arrange
      final log = DebugNetworkLog()..recordStarted(_call(1));

      // Act
      void addToCalls() => log.calls.add(_call(2));

      // Assert
      expect(addToCalls, throwsUnsupportedError);
    });
  });
}
