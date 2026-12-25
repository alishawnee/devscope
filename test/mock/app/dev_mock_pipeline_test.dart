import 'package:devscope/devscope.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_app_fixtures.dart';

// The kit's own interceptors (capture, chaos, mocks) on a real Dio, wired
// as an app wires them: `DevScope.dioInterceptors()` and then the app's.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeNetworkAdapter adapter;
  late Dio dio;
  late List<String> appSaw;

  setUp(() async {
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        mocks: const DevMockConfig(
          source: DevMockSource.map(testShopMocks),
          enabledByDefault: true,
        ),
      ),
    );
    await DevMocks.instance.ready;
    adapter = FakeNetworkAdapter();
    appSaw = [];
    final appInterceptor = InterceptorsWrapper(
      onRequest: (options, handler) {
        appSaw.add('request ${options.path}');
        handler.next(options);
      },
      onResponse: (response, handler) {
        appSaw.add('response ${response.statusCode}');
        handler.next(response);
      },
    );
    dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
      ..httpClientAdapter = adapter
      ..interceptors.addAll(DevScope.dioInterceptors())
      ..interceptors.add(appInterceptor);
  });

  tearDown(DevScope.reset);

  group('a mocked call goes through the whole pipeline', () {
    test('should be recorded by the network inspector as a mock', () async {
      // Arrange

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      final call = DebugNetworkLog.instance.calls.single;
      expect(response.data, {
        'items': [
          {'id': 1},
        ],
      });
      expect(call.mock, 'products.list › ok');
      expect(call.statusCode, 200);
      expect(adapter.requestCount, 0);
    });

    test('should reach only the response side of later interceptors', () async {
      // Arrange

      // Act
      await dio.get<Object?>('/v1/products');
      await dio.get<Object?>('/v1/profile');

      // Assert: the mock answers before the app's request interceptors run.
      expect(appSaw, ['response 200', 'request /v1/profile', 'response 200']);
      expect(adapter.requestCount, 1);
    });

    test('should not be labelled a mock when retried with mocks off', () async {
      // Arrange
      final first = await dio.get<Object?>('/v1/products');
      DevMocks.instance.disable();

      // Act
      await dio.fetch<Object?>(first.requestOptions);

      // Assert
      final calls = DebugNetworkLog.instance.calls;
      expect(calls, hasLength(2));
      expect(calls.first.mock, isNull);
      expect(calls.last.mock, 'products.list › ok');
      expect(adapter.requestCount, 1);
    });

    test('should go to the network once the kit is reset', () async {
      // Arrange
      await dio.get<Object?>('/v1/products');

      // Act
      DevScope.reset();
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(response.data, {'real': true});
      expect(DebugNetworkLog.instance.calls.single.mock, isNull);
    });
  });

  group('chaos runs before the mocks', () {
    test('should still mock a call that chaos only slows down', () async {
      // Arrange
      DebugNetworkChaos.instance.setLatency(const Duration(milliseconds: 1));

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      final call = DebugNetworkLog.instance.calls.single;
      expect(response.statusCode, 200);
      expect(call.mock, 'products.list › ok');
      expect(call.injectedFault, 'Delay 1 ms');
    });

    test('should fail only the endpoint a chaos rule names', () async {
      // Arrange
      DebugNetworkChaos.instance.addRule(
        path: '/v1/orders',
        fault: DebugNetworkFault.serverError,
      );

      // Act
      final products = await dio.get<Object?>('/v1/products');
      final failure = await _failureOf(dio.post<Object?>('/v1/orders'));

      // Assert
      final calls = DebugNetworkLog.instance.calls;
      final order = calls.firstWhere((call) => call.method == 'POST');
      final list = calls.firstWhere((call) => call.method == 'GET');
      expect(products.statusCode, 200);
      expect(failure.response?.statusCode, 500);
      expect(order.injectedFault, isNotNull);
      expect(order.mock, isNull);
      expect(list.mock, 'products.list › ok');
      expect(adapter.requestCount, 0);
    });
  });
}

Future<DioException> _failureOf(Future<Object?> request) async {
  try {
    await request;
  } on DioException catch (failure) {
    return failure;
  }
  fail('The request did not fail');
}
