import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/network/export/debug_network_mock_file.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugMockFileFor', () {
    test('should write a mock that answers like the call', () {
      // Arrange
      final file = debugMockFileFor(
        _call(
          path: '/v1/users/****4567/orders/42',
          statusCode: 201,
          responseBody: const {'id': 42, 'note': '{{not a template}}'},
        ),
      )!;
      final set = DevMockSet.load({
        'dev_mocks.yaml': 'version: 1\n',
        'endpoints/${file.name}': file.content,
      });
      final engine = DevMockEngine(set);
      addTearDown(engine.dispose);

      // Act
      final result = engine.handle(
        DevMockRequest(method: 'GET', path: '/v1/users/7/orders/8'),
      )!;

      // Assert
      expect(set.issues, isEmpty);
      expect(file.name, 'v1.users.value.orders.id.get.yaml');
      expect(result.status, 201);
      expect(result.json, {'id': 42, 'note': '{{not a template}}'});
    });

    test('should keep the content type of a text body', () {
      // Act
      final file = debugMockFileFor(
        _call(
          responseBody: '<a/>',
          responseHeaders: const {
            'content-type': 'text/xml',
            'x-request-id': 'r1',
          },
        ),
      )!;

      // Assert
      expect(file.content, contains('content-type: text/xml'));
      expect(file.content, isNot(contains('x-request-id')));
    });

    test('should write a JSON string body with its quotes', () {
      // Arrange
      final file = debugMockFileFor(
        _call(
          path: '/v1/state',
          responseBody: 'done',
          responseHeaders: const {'content-type': 'application/json'},
        ),
      )!;
      final engine = DevMockEngine(
        DevMockSet.load({
          'dev_mocks.yaml': 'version: 1\n',
          'endpoints/${file.name}': file.content,
        }),
      );
      addTearDown(engine.dispose);

      // Act
      final result = engine.handle(
        DevMockRequest(method: 'GET', path: '/v1/state'),
      )!;

      // Assert
      expect(result.body, '"done"');
    });

    test('should write a body that is not plain JSON', () {
      // Act
      final file = debugMockFileFor(
        _call(responseBody: {'at': DateTime.utc(2026)}),
      )!;

      // Assert
      expect(file.content, contains('2026-01-01 00:00:00.000Z'));
    });

    test('should refuse a call without a whole answer', () {
      expect(debugMockFileFor(_call(statusCode: null)), isNull);
      expect(
        debugMockFileFor(
          _call(responseBody: 'abc… (truncated, 1048576 bytes)'),
        ),
        isNull,
      );
    });
  });
}

DebugNetworkCall _call({
  String path = '/v1/profile',
  int? statusCode = 200,
  Object? responseBody,
  Map<String, String> responseHeaders = const {},
}) => DebugNetworkCall(
  id: 1,
  method: 'GET',
  url: 'https://api.example.com$path?page=1',
  requestHeaders: const {},
  requestBody: null,
  startedAt: DateTime.utc(2026, 3, 1, 10),
  statusCode: statusCode,
  responseHeaders: responseHeaders,
  responseBody: responseBody,
);
