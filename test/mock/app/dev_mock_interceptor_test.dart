import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/widgets/debug_network_call_tile.dart';
import 'package:dio/dio.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_logger.dart';
import 'mock_app_fixtures.dart';

void main() {
  setUpAll(initTestLogger);

  late DevMocks mocks;
  late DebugNetworkLog networkLog;
  late DebugNetworkChaos chaos;
  late FakeNetworkAdapter adapter;
  late Dio dio;

  Future<void> configure({
    DevMockUnmatched? unmatched,
    DevMockTransform? transform,
  }) => mocks.configure(
    DevMockConfig(
      source: const DevMockSource.map(testShopMocks),
      enabledByDefault: true,
      unmatched: unmatched,
      transform: transform,
    ),
  );

  setUp(() async {
    mocks = DevMocks.forTest(
      clock: () => DateTime.utc(2026),
      random: Random(1),
    );
    await configure();
    networkLog = DebugNetworkLog(capacity: 20);
    chaos = DebugNetworkChaos();
    adapter = FakeNetworkAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
      ..httpClientAdapter = adapter
      ..interceptors.addAll([
        DebugNetworkCaptureInterceptor(
          recorder: DebugNetworkRecorder.forTest(networkLog: networkLog),
        ),
        DebugNetworkChaosInterceptor(chaos: chaos),
        DevMockInterceptor(mocks: mocks),
      ]);
  });

  tearDown(() => mocks.reset());

  group('DevMockInterceptor answers matched requests from the mocks', () {
    test('should answer without reaching the network', () async {
      // Arrange

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(response.statusCode, 200);
      expect(response.data, {
        'items': [
          {'id': 1},
        ],
      });
      expect(adapter.requestCount, 0);
    });

    test('should pick the response whose when rules hold', () async {
      // Arrange

      // Act
      final response = await dio.get<Object?>(
        '/v1/products',
        queryParameters: {'category': 'none'},
      );

      // Assert
      expect(response.data, {'items': <Object?>[]});
    });

    test('should answer with the forced response', () async {
      // Arrange
      mocks.forceResponse('products.list', 'server_error');

      // Act
      final failure = await _failureOf(dio.get<Object?>('/v1/products'));

      // Assert
      expect(failure.type, DioExceptionType.badResponse);
      expect(failure.response?.statusCode, 500);
      expect(failure.response?.data, {'error': 'boom'});
    });

    test('should answer with the active scenario\'s response', () async {
      // Arrange
      mocks.activateScenario('server_down');

      // Act
      final failure = await _failureOf(dio.get<Object?>('/v1/products'));

      // Assert
      expect(failure.response?.statusCode, 500);
    });

    test('should resolve a status the request accepts', () async {
      // Arrange
      mocks.forceResponse('products.list', 'server_error');

      // Act
      final response = await dio.get<Object?>(
        '/v1/products',
        options: Options(validateStatus: (_) => true),
      );

      // Assert
      expect(response.statusCode, 500);
    });

    test('should type the body for the response type', () async {
      // Arrange

      // Act
      // Dio turns `plain` into `json` for a type argument other than
      // String or dynamic, as for a real server: ask for text with one.
      final plain = await dio.get<String>(
        '/v1/products',
        options: Options(responseType: ResponseType.plain),
      );
      final untyped = await dio.get<dynamic>(
        '/v1/products',
        options: Options(responseType: ResponseType.plain),
      );
      final bytes = await dio.get<Object?>(
        '/v1/products',
        options: Options(responseType: ResponseType.bytes),
      );

      // Assert
      expect(plain.data, '{"items":[{"id":1}]}');
      expect(untyped.data, plain.data);
      expect(bytes.data, isA<Uint8List>());
      expect(utf8.decode(bytes.data! as Uint8List), plain.data);
    });

    test('should match on a JSON request body', () async {
      // Arrange

      // Act
      final response = await dio.post<Object?>(
        '/v1/secure',
        data: {'pin': '1234'},
      );

      // Assert
      expect(response.data, {'ok': true});
    });

    test('should match on the fields of a model sent as the body', () async {
      // Arrange

      // Act
      final response = await dio.post<Object?>(
        '/v1/secure',
        data: const _PinRequest('1234'),
      );

      // Assert
      expect(response.data, {'ok': true});
      expect(adapter.requestCount, 0);
    });
  });

  group('DevMockInterceptor follows the unmatched policy', () {
    test('should send an unmatched request to the network', () async {
      // Arrange

      // Act
      final response = await dio.get<Object?>('/v1/unknown');

      // Assert
      expect(adapter.requestCount, 1);
      expect(response.data, {'real': true});
      expect(networkLog.calls.single.mock, isNull);
    });

    test('should fail an unmatched request with 404 with error', () async {
      // Arrange
      await configure(unmatched: const DevMockUnmatched.error());

      // Act
      final failure = await _failureOf(dio.get<Object?>('/v1/unknown'));

      // Assert
      expect(adapter.requestCount, 0);
      expect(failure.response?.statusCode, 404);
      expect(
        failure.response?.data,
        containsPair('error', 'dev_mock_unmatched'),
      );
      expect(networkLog.calls.single.mock, 'unmatched (404)');
    });
  });

  group('DevMockInterceptor fails faults like the real failures', () {
    test('should fail a timeout as a connection timeout', () async {
      // Arrange
      mocks.forceResponse('orders.create', 'timeout');

      // Act
      final failure = await _failureOf(dio.post<Object?>('/v1/orders'));

      // Assert
      expect(failure.type, DioExceptionType.connectionTimeout);
      expect(adapter.requestCount, 0);
    });

    test('should fail offline and a reset as connection errors', () async {
      // Arrange
      mocks.forceResponse('orders.create', 'offline');

      // Act
      final offline = await _failureOf(dio.post<Object?>('/v1/orders'));
      mocks.forceResponse('orders.create', 'reset');
      final reset = await _failureOf(dio.post<Object?>('/v1/orders'));

      // Assert
      expect(offline.type, DioExceptionType.connectionError);
      expect(reset.type, DioExceptionType.connectionError);
    });

    test('should answer an empty response with no body', () async {
      // Arrange
      mocks.forceResponse('orders.create', 'empty');

      // Act
      final response = await dio.post<Object?>('/v1/orders');

      // Assert
      expect(response.statusCode, 200);
      expect(response.data, isNull);
    });

    test('should let chaos win over the mocks', () async {
      // Arrange
      chaos.setGlobalFault(DebugNetworkFault.offline);

      // Act
      final failure = await _failureOf(dio.get<Object?>('/v1/products'));

      // Assert
      expect(failure.type, DioExceptionType.connectionError);
      expect(networkLog.calls.single.injectedFault, isNotNull);
      expect(networkLog.calls.single.mock, isNull);
    });
  });

  group('DevMockInterceptor waits the mock delay', () {
    testWidgets('should answer only once the delay has passed', (tester) async {
      // Arrange
      Response<Object?>? response;
      dio.get<Object?>('/v1/slow').then((value) => response = value);

      // Act
      await tester.pump(const Duration(seconds: 1));
      final answeredEarly = response != null;
      await tester.pump(const Duration(seconds: 1, milliseconds: 10));

      // Assert
      expect(answeredEarly, isFalse);
      expect(response?.data, {'done': true});
    });

    test('should stop waiting when the request is cancelled', () async {
      // Arrange
      final cancelToken = CancelToken();
      final watch = Stopwatch()..start();

      // Act
      final request = _failureOf(
        dio.get<Object?>('/v1/slow', cancelToken: cancelToken),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancelToken.cancel('left the screen');
      final failure = await request;

      // Assert
      expect(failure.type, DioExceptionType.cancel);
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      expect(adapter.requestCount, 0);
    });

    test('should time out a delay longer than the receiveTimeout', () async {
      // Arrange
      final options = Options(receiveTimeout: const Duration(milliseconds: 30));

      // Act
      final failure = await _failureOf(
        dio.get<Object?>('/v1/slow', options: options),
      );

      // Assert
      expect(failure.type, DioExceptionType.receiveTimeout);
      expect(adapter.requestCount, 0);
    });
  });

  group('DevMockInterceptor waits for the mocks being read', () {
    Dio dioServing(DevMocks served) =>
        Dio(BaseOptions(baseUrl: 'https://api.example.com'))
          ..httpClientAdapter = adapter
          ..interceptors.add(DevMockInterceptor(mocks: served));

    test('should mock a call made before the kept switch is read', () async {
      // Arrange
      final file = MemoryTextFile()..text = '{"enabled": true}';
      final source = _HeldSource(testShopMocks);
      final served = DevMocks.forTest(selectionFile: file);
      addTearDown(served.reset);
      final configured = served.configure(
        DevMockConfig(source: source, persistSelection: true),
      );

      // Act
      final request = dioServing(served).get<Object?>('/v1/products');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      source.release();
      await configured;
      final response = await request;

      // Assert
      expect(adapter.requestCount, 0);
      expect(response.data, {
        'items': [
          {'id': 1},
        ],
      });
    });

    test('should let a call through when reading takes too long', () async {
      // Arrange
      final source = _HeldSource(testShopMocks);
      final served = DevMocks.forTest();
      addTearDown(served.reset);
      unawaited(
        served.configure(
          DevMockConfig(
            source: source,
            enabledByDefault: true,
            readyTimeout: const Duration(milliseconds: 30),
          ),
        ),
      );

      // Act
      final response = await dioServing(served).get<Object?>('/v1/products');

      // Assert
      expect(adapter.requestCount, 1);
      expect(response.data, {'real': true});
      expect(served.loadState, DevMocksLoadState.loading);
    });

    test('should let nothing out with unmatched: error while the mocks are '
        'not read', () async {
      // Arrange
      final slow = DevMocks.forTest();
      final failed = DevMocks.forTest();
      addTearDown(slow.reset);
      addTearDown(failed.reset);
      unawaited(
        slow.configure(
          DevMockConfig(
            source: _HeldSource(testShopMocks),
            enabledByDefault: true,
            unmatched: const DevMockUnmatched.error(),
            readyTimeout: const Duration(milliseconds: 30),
          ),
        ),
      );
      await failed.configure(
        DevMockConfig(
          source: DevMockSource.assets('no/such/folder'),
          enabledByDefault: true,
          unmatched: const DevMockUnmatched.error(),
        ),
      );

      for (final served in [slow, failed]) {
        // Act
        final failure = await _failureOf(
          dioServing(served).get<Object?>('/v1/products'),
        );

        // Assert
        expect(failure.response?.statusCode, 500);
        expect(
          failure.response?.data,
          containsPair('error', 'dev_mock_not_read'),
        );
      }
      expect(failed.loadState, DevMocksLoadState.failed);
      expect(adapter.requestCount, 0);
    });

    test('should not wait when the mocks are off and nothing is kept', () {
      // Arrange
      final source = _HeldSource(testShopMocks);
      final served = DevMocks.forTest();
      addTearDown(served.reset);
      unawaited(served.configure(DevMockConfig(source: source)));

      // Act
      final response = dioServing(served).get<Object?>('/v1/products');

      // Assert
      expect(
        response.timeout(const Duration(seconds: 1)),
        completion(isA<Response<Object?>>()),
      );
    });
  });

  group('DevMockInterceptor runs the app transform', () {
    String seal(Object? value) => base64Encode(utf8.encode(jsonEncode(value)));
    Object? open(String text) => jsonDecode(utf8.decode(base64Decode(text)));

    DevMockTransform envelope() => DevMockTransform.functions(
      decodeRequest: (request) => request.withBody(
        open(
          (request.decodedBody.value! as Map<String, Object?>)['envelope']!
              as String,
        ),
      ),
      encodeResponse: (request, result) =>
          result.copyWith(body: seal(result.json)),
    );

    setUp(() => configure(transform: envelope()));

    test('should match the decoded body and encode the answer', () async {
      // Arrange
      final envelope = {
        'envelope': seal({'pin': '1234'}),
      };

      // Act
      final response = await dio.post<Object?>('/v1/secure', data: envelope);

      // Assert
      expect(response.data, isA<String>());
      expect(open(response.data! as String), {'ok': true});
    });

    test('should encode a refused answer too', () async {
      // Arrange
      final envelope = {
        'envelope': seal({'pin': '0000'}),
      };

      // Act
      final failure = await _failureOf(
        dio.post<Object?>('/v1/secure', data: envelope),
      );

      // Assert
      expect(failure.response?.statusCode, 401);
      expect(open(failure.response!.data! as String), {'ok': false});
    });

    test('should let the request through when the transform throws', () async {
      // Arrange
      final notAnEnvelope = {'pin': '1234'};

      // Act
      final response = await dio.post<Object?>(
        '/v1/secure',
        data: notAnEnvelope,
      );

      // Assert
      expect(adapter.requestCount, 1);
      expect(response.data, {'real': true});
    });

    test('should answer 500 when the transform throws with unmatched: '
        'error', () async {
      // Arrange
      await configure(
        unmatched: const DevMockUnmatched.error(),
        transform: envelope(),
      );

      // Act
      final failure = await _failureOf(
        dio.post<Object?>('/v1/secure', data: {'pin': '1234'}),
      );

      // Assert
      expect(adapter.requestCount, 0);
      expect(failure.response?.statusCode, 500);
      expect(
        failure.response?.data,
        containsPair('error', 'dev_mock_transform_failed'),
      );
      expect(
        networkLog.calls.single.mock,
        DevMockInterceptor.transformFailureLabel,
      );
    });

    DevMockTransform failingEncoder() => DevMockTransform.functions(
      encodeResponse: (request, result) => throw StateError('no key'),
    );

    test('should let the request through when encodeResponse throws', () async {
      // Arrange
      await configure(transform: failingEncoder());

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(adapter.requestCount, 1);
      expect(response.data, {'real': true});
      expect(networkLog.calls.single.mock, isNull);
    });

    test('should answer 500 when encodeResponse throws with unmatched: '
        'error', () async {
      // Arrange
      await configure(
        unmatched: const DevMockUnmatched.error(),
        transform: failingEncoder(),
      );

      // Act
      final failure = await _failureOf(dio.get<Object?>('/v1/products'));

      // Assert
      expect(adapter.requestCount, 0);
      expect(failure.response?.statusCode, 500);
      final body = failure.response?.data as Map<String, Object?>?;
      expect(body, containsPair('error', 'dev_mock_transform_failed'));
      expect(body?['message'], contains('encodeResponse'));
      expect(
        networkLog.calls.single.mock,
        DevMockInterceptor.transformFailureLabel,
      );
    });

    test('should decode a new JSON body the transform gives', () async {
      // Arrange
      await configure(
        transform: DevMockTransform.functions(
          encodeResponse: (request, result) =>
              result.copyWith(body: '{"wrapped": true}'),
        ),
      );

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(response.data, {'wrapped': true});
    });
  });

  group('DevMockInterceptor records mocked calls in the network log', () {
    test('should tag the call with its endpoint and response', () async {
      // Arrange

      // Act
      await dio.get<Object?>('/v1/products');

      // Assert
      final call = networkLog.calls.single;
      expect(call.mock, 'products.list › ok');
      expect(call.statusCode, 200);
    });

    test('should keep a request on the device when its mock fails, with '
        'unmatched: error', () async {
      // Arrange
      await mocks.configure(
        const DevMockConfig(
          source: DevMockSource.map({
            'dev_mocks.yaml': 'version: 1\n',
            'endpoints/pay.yaml':
                'request: {method: POST, path: /v1/pay}\n'
                'responses:\n'
                '  - name: ok\n'
                '    body: "{{json request.body}}"\n',
          }),
          enabledByDefault: true,
          unmatched: DevMockUnmatched.error(),
        ),
      );

      // Act
      // Not a JSON value: writing it into the answer fails.
      final failure = await _failureOf(
        dio.post<Object?>('/v1/pay', data: {'amount': double.nan}),
      );

      // Assert
      expect(adapter.requestCount, 0);
      expect(failure.response?.statusCode, 500);
      expect(failure.response?.data, containsPair('error', 'dev_mock_failed'));
      expect(networkLog.calls.single.mock, DevMockInterceptor.mockFailureLabel);
    });

    test('should tag a mocked fault too', () async {
      // Arrange
      mocks.forceResponse('orders.create', 'timeout');

      // Act
      await _failureOf(dio.post<Object?>('/v1/orders'));

      // Assert
      final call = networkLog.calls.single;
      expect(call.mock, 'orders.create › timeout');
      expect(call.errorDescription, isNotNull);
    });

    testWidgets('should show a MOCK badge on the call', (tester) async {
      // Arrange
      await tester.runAsync(() => dio.get<Object?>('/v1/products'));

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DebugNetworkCallTile(
              call: networkLog.calls.single,
              onTap: () {},
            ),
          ),
        ),
      );

      // Assert
      expect(find.textContaining('MOCK products.list › ok'), findsOneWidget);
    });
  });

  group('DevMockInterceptor passes requests on when the mocks are off', () {
    test('should pass a request on when the switch is off', () async {
      // Arrange
      mocks.disable();

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(adapter.requestCount, 1);
      expect(response.data, {'real': true});
    });

    test('should pass a request on when the kit is off', () async {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      addTearDown(() => DebugKitRuntime.isEnabledOverride = null);

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(adapter.requestCount, 1);
      expect(response.data, {'real': true});
      expect(mocks.recentEvents, isEmpty);
    });
  });
}

/// A source whose files arrive only on [release].
class _HeldSource extends DevMockSource {
  _HeldSource(this.files);

  final Map<String, String> files;
  final Completer<void> _released = Completer<void>();

  void release() => _released.complete();

  @override
  String get description => 'A held source';

  @override
  Future<Map<String, String>> read() async {
    await _released.future;
    return files;
  }
}

Future<DioException> _failureOf(Future<Object?> request) async {
  try {
    await request;
  } on DioException catch (failure) {
    return failure;
  }
  fail('The request did not fail');
}

/// A request model, as apps give them to Dio.
class _PinRequest {
  const _PinRequest(this.pin);

  final String pin;

  Map<String, Object?> toJson() => {'pin': pin};
}
