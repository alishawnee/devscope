import 'package:devscope/src/network/capture/debug_request_extras.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugRequestExtras keeps the call id', () {
    test('should read back the call id it set', () {
      // Arrange
      final options = RequestOptions(path: '/v1/profile');

      // Act
      DebugRequestExtras.setCallId(options, 42);

      // Assert
      expect(DebugRequestExtras.callIdOf(options), 42);
      expect(options.extra[DebugRequestExtras.callIdKey], 42);
    });

    test('should read null when no call id was set', () {
      // Arrange
      final options = RequestOptions(path: '/v1/profile');

      // Act
      final callId = DebugRequestExtras.callIdOf(options);

      // Assert
      expect(callId, isNull);
    });

    test('should read null when the extra is not an int', () {
      // Arrange
      final options = RequestOptions(
        path: '/v1/profile',
        extra: {DebugRequestExtras.callIdKey: '42'},
      );

      // Act
      final callId = DebugRequestExtras.callIdOf(options);

      // Assert
      expect(callId, isNull);
    });

    test('should remove the key when set to null', () {
      // Arrange
      final options = RequestOptions(path: '/v1/profile');
      DebugRequestExtras.setCallId(options, 42);

      // Act
      DebugRequestExtras.setCallId(options, null);

      // Assert
      expect(options.extra.containsKey(DebugRequestExtras.callIdKey), isFalse);
    });
  });

  group('DebugRequestExtras keeps the injected fault', () {
    test('should read back the fault label it set', () {
      // Arrange
      final options = RequestOptions(path: '/v1/profile');

      // Act
      DebugRequestExtras.setInjectedFault(options, 'Timeout');

      // Assert
      expect(DebugRequestExtras.injectedFaultOf(options), 'Timeout');
    });

    test('should read null when the extra is not a string', () {
      // Arrange
      final options = RequestOptions(
        path: '/v1/profile',
        extra: {DebugRequestExtras.injectedFaultKey: 500},
      );

      // Act
      final fault = DebugRequestExtras.injectedFaultOf(options);

      // Assert
      expect(fault, isNull);
    });

    test('should clear a retried call fault without touching its id', () {
      // Arrange
      final options = RequestOptions(path: '/v1/profile');
      DebugRequestExtras.setCallId(options, 7);
      DebugRequestExtras.setInjectedFault(options, 'Offline');

      // Act
      DebugRequestExtras.setInjectedFault(options, null);

      // Assert
      expect(
        options.extra.containsKey(DebugRequestExtras.injectedFaultKey),
        isFalse,
      );
      expect(DebugRequestExtras.callIdOf(options), 7);
    });
  });
}
