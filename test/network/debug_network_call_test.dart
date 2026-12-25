import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('should find a call by Arabic text of its URL', () {
    // Arrange
    final call = DebugNetworkCall(
      id: 1,
      method: 'GET',
      url: '${Uri.parse('https://api.example.com/v1/ملف?q=مرحبا')}',
      requestHeaders: const {},
      requestBody: null,
      startedAt: DateTime(2026),
    );

    // Assert
    expect(call.matchesSearch('ملف'), isTrue);
    expect(call.matchesSearch('مرحبا'), isTrue);
    expect(call.matchesSearch('%D9%85%D9%84'), isTrue);
    expect(call.matchesSearch('صورة'), isFalse);
  });

  group('DebugNetworkCall derives its outcome from the status or the error', () {
    final cases =
        <({int? statusCode, String? error, DebugNetworkCallOutcome outcome})>[
          (
            statusCode: null,
            error: null,
            outcome: DebugNetworkCallOutcome.pending,
          ),
          (
            statusCode: 200,
            error: null,
            outcome: DebugNetworkCallOutcome.success,
          ),
          (
            statusCode: 404,
            error: null,
            outcome: DebugNetworkCallOutcome.clientError,
          ),
          (
            statusCode: 503,
            error: null,
            outcome: DebugNetworkCallOutcome.serverError,
          ),
          (
            statusCode: null,
            error: 'No connection',
            outcome: DebugNetworkCallOutcome.failed,
          ),
          (
            statusCode: 302,
            error: null,
            outcome: DebugNetworkCallOutcome.success,
          ),
          (
            statusCode: 101,
            error: null,
            outcome: DebugNetworkCallOutcome.success,
          ),
        ];
    for (final testCase in cases) {
      test(
        'should be ${testCase.outcome.name} for status ${testCase.statusCode} and error ${testCase.error}',
        () {
          // Arrange
          final call = _callWith(
            statusCode: testCase.statusCode,
            errorDescription: testCase.error,
          );

          // Act
          final outcome = call.outcome;

          // Assert
          expect(outcome, testCase.outcome);
        },
      );
    }
  });

  group(
    'DebugNetworkCall matches a search over URL, method, status and request id',
    () {
      test('should match part of the path ignoring case', () {
        // Arrange
        final call = _callWith(statusCode: 200);

        // Act
        final isMatch = call.matchesSearch('PROFILE');

        // Assert
        expect(isMatch, isTrue);
      });

      test('should match the status code', () {
        // Arrange
        final call = _callWith(statusCode: 404);

        // Act
        final isMatch = call.matchesSearch('404');

        // Assert
        expect(isMatch, isTrue);
      });

      test('should match the request id header', () {
        // Arrange
        final call = _callWith(
          statusCode: 200,
          requestHeaders: {'X-Request-Id': 'abc-123'},
        );

        // Act
        final isMatch = call.matchesSearch('abc-123');

        // Assert
        expect(isMatch, isTrue);
        expect(call.requestId, 'abc-123');
      });

      test('should match a value inside the response body', () {
        // Arrange
        final call = _callWith(
          statusCode: 200,
          responseBody: const {'businessName': 'Dev Restaurant'},
        );

        // Act
        final isMatch = call.matchesSearch('restaurant');

        // Assert
        expect(isMatch, isTrue);
      });

      test('should not match an unrelated query', () {
        // Arrange
        final call = _callWith(statusCode: 200);

        // Act
        final isMatch = call.matchesSearch('wallet');

        // Assert
        expect(isMatch, isFalse);
      });
    },
  );

  group(
    'DebugNetworkCall completedWith keeps the request and adds the response',
    () {
      test('should keep the request and set the status and duration', () {
        // Arrange
        final pendingCall = _callWith();

        // Act
        final completedCall = pendingCall.completedWith(
          statusCode: 201,
          duration: const Duration(milliseconds: 120),
        );

        // Assert
        expect(completedCall.id, pendingCall.id);
        expect(completedCall.url, pendingCall.url);
        expect(completedCall.statusCode, 201);
        expect(completedCall.duration, const Duration(milliseconds: 120));
      });
    },
  );
}

DebugNetworkCall _callWith({
  int? statusCode,
  String? errorDescription,
  Map<String, String> requestHeaders = const {},
  Object? responseBody,
}) {
  return DebugNetworkCall(
    responseBody: responseBody,
    id: 1,
    method: 'GET',
    url: 'https://api.example.com/v1/profile',
    requestHeaders: requestHeaders,
    requestBody: null,
    startedAt: DateTime(2026, 12, 8, 10),
    statusCode: statusCode,
    errorDescription: errorDescription,
  );
}
