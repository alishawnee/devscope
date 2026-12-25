import 'package:devscope/src/network/models/debug_endpoint_timing.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  var lastId = 0;

  DebugNetworkCall call(
    String path,
    int? milliseconds, {
    String method = 'GET',
    String host = 'api.example.com',
    int? statusCode = 200,
    String? errorDescription,
    String? mock,
    String? injectedFault,
  }) => DebugNetworkCall(
    id: ++lastId,
    method: method,
    url: 'https://$host$path',
    requestHeaders: const {},
    requestBody: null,
    startedAt: DateTime(2026, 12, 25),
    statusCode: statusCode,
    errorDescription: errorDescription,
    duration: milliseconds == null
        ? null
        : Duration(milliseconds: milliseconds),
    mock: mock,
    injectedFault: injectedFault,
  );

  test('should count an endpoint once, whatever its ids and query', () {
    // Arrange
    final slowest = call('/v1/orders/2?page=1', 3000);

    // Act
    final timing = debugEndpointTimings([
      call('/v1/orders/1', 1000),
      slowest,
      call('/v1/orders/****9f3a', 500, statusCode: 500),
    ]).single;

    // Assert
    expect(timing.name, 'GET /v1/orders/{id}');
    expect(timing.average, const Duration(milliseconds: 1500));
    expect(timing.slowestCall, same(slowest));
    expect(
      timing.summary,
      'average 1.5 s · longest 3.0 s · 3 calls · 1 failed',
    );
  });

  test('should count a code with four digits as an id, not a version', () {
    // Act
    final timings = debugEndpointTimings([
      call('/v2/orders/ORD-20451', 100),
      call('/v2/orders/ORD-20452', 100),
      call('/v3/orders/ORD-20453', 100),
    ]);

    // Assert
    expect([
      for (final timing in timings) timing.path,
    ], unorderedEquals(['/v2/orders/{id}', '/v3/orders/{id}']));
  });

  test('should not call an endpoint fast because the phone was offline', () {
    // Act
    final timings = debugEndpointTimings([
      call('/slow', 4000),
      call('/slow', 3, statusCode: null, errorDescription: 'No connection'),
      call('/never', 3, statusCode: null, errorDescription: 'No connection'),
    ]);

    // Assert
    expect(timings.single.average, const Duration(seconds: 4));
    expect(timings.single.callCount, 2);
    expect(timings.single.failedCount, 1);
  });

  test('should tell apart methods and hosts', () {
    // Act
    final timings = debugEndpointTimings([
      call('/v1/orders', 100),
      call('/v1/orders', 200, method: 'POST'),
      call('/v1/orders', 300, host: 'other.example.com'),
    ]);

    // Assert
    expect(timings, hasLength(3));
  });

  test('should order by the average, the longest or the total', () {
    // Arrange
    final calls = [
      for (var index = 0; index < 20; index++) call('/often', 400),
      call('/steady', 1000),
      call('/uneven', 100),
      call('/uneven', 100),
      call('/uneven', 2000),
    ];
    List<String> pathsBy(DebugEndpointOrder order) => [
      for (final timing in debugEndpointTimings(calls, order: order))
        timing.path,
    ];

    // Assert
    expect(pathsBy(DebugEndpointOrder.average), [
      '/steady',
      '/uneven',
      '/often',
    ]);
    expect(pathsBy(DebugEndpointOrder.longest), [
      '/uneven',
      '/steady',
      '/often',
    ]);
    expect(pathsBy(DebugEndpointOrder.total), ['/often', '/uneven', '/steady']);
  });

  test('should leave out what says nothing about the server', () {
    // Act
    final timings = debugEndpointTimings([
      call('/pending', null, statusCode: null),
      call('/mocked', 900, mock: 'orders › ok'),
      call('/delayed', 900, injectedFault: 'Delay 800 ms'),
      call(
        '/left',
        900,
        statusCode: null,
        errorDescription: 'Request cancelled',
      ),
      call('/lost', 900, statusCode: null, errorDescription: 'Receive timeout'),
    ]);

    // Assert
    expect(timings.single.path, '/lost');
    expect(timings.single.failedCount, 1);
  });
}
