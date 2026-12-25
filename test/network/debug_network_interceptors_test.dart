import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';

import '../utils/test_logger.dart';

void main() {
  setUpAll(initTestLogger);

  late DebugNetworkLog networkLog;
  late DebugNetworkChaos chaos;
  late _FakeHttpClientAdapter adapter;
  late Dio dio;

  setUp(() {
    networkLog = DebugNetworkLog(capacity: 10);
    chaos = DebugNetworkChaos();
    adapter = _FakeHttpClientAdapter(
      body: '{"name": "Shop", "phoneNumber": "+9647701234567"}',
    );
    dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
      ..httpClientAdapter = adapter
      ..interceptors.addAll([
        DebugNetworkCaptureInterceptor(
          recorder: DebugNetworkRecorder.forTest(networkLog: networkLog),
        ),
        DebugNetworkChaosInterceptor(chaos: chaos),
      ]);
  });

  group('DebugNetworkCaptureInterceptor records every call, masked', () {
    test(
      'should record a successful call with its status and duration',
      () async {
        // Arrange

        // Act
        await dio.get<Object?>('/v1/profile');

        // Assert
        final call = networkLog.calls.single;
        expect(call.method, 'GET');
        expect(call.url, 'https://api.example.com/v1/profile');
        expect(call.statusCode, 200);
        expect(call.duration, isNotNull);
        expect(call.outcome, DebugNetworkCallOutcome.success);
      },
    );

    test('should count the size of a text response in bytes', () async {
      // Arrange
      adapter.body = '"مرحبا"';

      // Act
      await dio.get<Object?>('/v1/greeting');

      // Assert
      // Five Arabic letters: 5 characters, 10 bytes in UTF-8.
      expect(networkLog.calls.single.responseSizeBytes, 10);
    });

    test('should tag the call with the screen on top', () async {
      // Arrange
      dio.interceptors
        ..clear()
        ..add(
          DebugNetworkCaptureInterceptor(
            recorder: DebugNetworkRecorder.forTest(
              networkLog: networkLog,
              currentScreen: () => '/accounts',
            ),
          ),
        );

      // Act
      await dio.get<Object?>('/v1/profile');

      // Assert
      final call = networkLog.calls.single;
      expect(call.screenLocation, '/accounts');
      expect(call.matchesSearch('/accounts'), isTrue);
    });

    test('should mask personal fields of the response body', () async {
      // Arrange

      // Act
      await dio.get<Object?>('/v1/profile');

      // Assert
      final responseBody = networkLog.calls.single.responseBody as Map;
      expect(responseBody['name'], 'Shop');
      expect(responseBody['phoneNumber'], '****4567');
    });

    test('should mask the authorization header of the request', () async {
      // Arrange

      // Act
      await dio.get<Object?>(
        '/v1/profile',
        options: Options(headers: {'Authorization': 'Bearer secret-token'}),
      );

      // Assert
      expect(
        networkLog.calls.single.requestHeaders['Authorization'],
        '(redacted)',
      );
    });

    test('should mask a secret field of the request body', () async {
      // Arrange

      // Act
      await dio.post<Object?>('/v1/auth/verify', data: {'otp': '123456'});

      // Assert
      final requestBody = networkLog.calls.single.requestBody as Map;
      expect(requestBody['otp'], '(redacted)');
    });

    test('should record a call that failed without a response', () async {
      // Arrange
      adapter.error = Exception('socket closed');

      // Act
      final request = dio.get<Object?>('/v1/profile');

      // Assert
      await expectLater(request, throwsA(isA<DioException>()));
      final call = networkLog.calls.single;
      expect(call.statusCode, isNull);
      expect(call.errorDescription, isNotNull);
      expect(call.outcome, DebugNetworkCallOutcome.failed);
    });
  });

  group('DebugNetworkChaosInterceptor injects faults and mocks', () {
    test('should pass the request on while the chaos is off', () async {
      // Arrange

      // Act
      await dio.get<Object?>('/v1/profile');

      // Assert
      expect(adapter.requestCount, 1);
      expect(networkLog.calls.single.injectedFault, isNull);
    });

    test('should fail as offline without sending the request', () async {
      // Arrange
      chaos.setGlobalFault(DebugNetworkFault.offline);

      // Act
      final request = dio.get<Object?>('/v1/profile');

      // Assert
      await expectLater(
        request,
        throwsA(
          isA<DioException>().having(
            (error) => error.type,
            'type',
            DioExceptionType.connectionError,
          ),
        ),
      );
      expect(adapter.requestCount, 0);
      expect(networkLog.calls.single.injectedFault, 'Offline');
    });

    test('should fail with a 401 response when the fault is 401', () async {
      // Arrange
      chaos.setGlobalFault(DebugNetworkFault.unauthorized);

      // Act
      final request = dio.get<Object?>('/v1/profile');

      // Assert
      await expectLater(
        request,
        throwsA(
          isA<DioException>().having(
            (error) => error.response?.statusCode,
            'status',
            401,
          ),
        ),
      );
      expect(networkLog.calls.single.statusCode, 401);
    });

    test('should fail as a timeout when the fault is a timeout', () async {
      // Arrange
      chaos.setGlobalFault(DebugNetworkFault.timeout);

      // Act
      final request = dio.get<Object?>('/v1/profile');

      // Assert
      await expectLater(
        request,
        throwsA(
          isA<DioException>().having(
            (error) => error.type,
            'type',
            DioExceptionType.connectionTimeout,
          ),
        ),
      );
    });

    test('should answer a matching endpoint with its mock response', () async {
      // Arrange
      chaos.addMockRule(
        path: '/v1/profile',
        statusCode: 200,
        body: '{"mocked": true}',
      );

      // Act
      final response = await dio.get<Object?>('/v1/profile');

      // Assert
      expect(response.data, {'mocked': true});
      expect(adapter.requestCount, 0);
      expect(networkLog.calls.single.injectedFault, 'Mock 200');
    });

    test(
      'should fail with the mock status when it is an error status',
      () async {
        // Arrange
        chaos.addMockRule(
          path: '/v1/profile',
          statusCode: 422,
          body: '{"message": "invalid"}',
        );

        // Act
        final request = dio.get<Object?>('/v1/profile');

        // Assert
        await expectLater(
          request,
          throwsA(
            isA<DioException>().having(
              (error) => error.response?.statusCode,
              'status',
              422,
            ),
          ),
        );
      },
    );

    test('should let a matching rule win over the global fault', () async {
      // Arrange
      chaos
        ..setGlobalFault(DebugNetworkFault.offline)
        ..addMockRule(path: '/v1/profile', body: '{"mocked": true}');

      // Act
      final response = await dio.get<Object?>('/v1/profile');

      // Assert
      expect(response.data, {'mocked': true});
    });

    test(
      'should answer the next signed-in request with a 401 once when the expiry is armed',
      () async {
        // Arrange
        chaos.armSessionExpiry();
        final signedInOptions = Options(headers: {'Authorization': 'Bearer t'});

        // Act
        final firstRequest = dio.get<Object?>(
          '/v1/profile',
          options: signedInOptions,
        );

        // Assert
        await expectLater(
          firstRequest,
          throwsA(
            isA<DioException>().having(
              (error) => error.response?.statusCode,
              'status',
              401,
            ),
          ),
        );
        await dio.get<Object?>('/v1/profile', options: signedInOptions);
        expect(adapter.requestCount, 1);
        expect(chaos.settings.isSessionExpiryArmed, isFalse);
      },
    );

    test(
      'should keep the expiry armed through a request without the token',
      () async {
        // Arrange
        chaos.armSessionExpiry();

        // Act
        await dio.get<Object?>('/v1/auth/otp/request');

        // Assert
        expect(chaos.settings.isSessionExpiryArmed, isTrue);
      },
    );

    test(
      'should leave a request that matches no rule to the global fault',
      () async {
        // Arrange
        chaos.addRule(path: '/v1/wallet', fault: DebugNetworkFault.serverError);

        // Act
        await dio.get<Object?>('/v1/profile');

        // Assert
        expect(adapter.requestCount, 1);
      },
    );
  });

  group('the interceptors keep requests working', () {
    test('should not mark a retry with the fault injected before it', () async {
      // Arrange
      chaos.armSessionExpiry();
      final signedInOptions = Options(headers: {'Authorization': 'Bearer t'});
      RequestOptions? failedOptions;
      try {
        await dio.get<Object?>('/v1/profile', options: signedInOptions);
      } on DioException catch (error) {
        failedOptions = error.requestOptions;
      }

      // Act
      await dio.fetch<Object?>(failedOptions!);

      // Assert
      expect(networkLog.calls.first.injectedFault, isNull);
      expect(networkLog.calls.last.injectedFault, isNotNull);
    });

    test('should send the request when reading the screen throws', () async {
      // Arrange
      final throwingDio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = adapter
        ..interceptors.add(
          DebugNetworkCaptureInterceptor(
            recorder: DebugNetworkRecorder.forTest(networkLog: networkLog),
          ),
        );
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          currentRouteLocation: () => throw StateError('router not mounted'),
          opensOnShake: false,
        ),
      );
      addTearDown(DevScope.reset);

      // Act
      final response = await throwingDio.get<Object?>('/v1/profile');

      // Assert
      expect(response.statusCode, 200);
    });
  });

  group('network chaos keeps its log lines masked', () {
    test('should not log a card number in the path', () async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));
      addTearDown(DevScope.reset);
      chaos.addRule(path: '/accounts', fault: DebugNetworkFault.offline);

      // Act
      await expectLater(
        dio.get<Object?>('/accounts/4111111111111111/balance'),
        throwsA(isA<DioException>()),
      );

      // Assert
      final lines = talker.history.map((entry) => entry.generateTextMessage());
      expect(lines.join('\n'), contains('****1111'));
      expect(lines.join('\n'), isNot(contains('4111111111111111')));
    });
  });

  group('a mock rule answers as the client would', () {
    test('should give text to a client that asks for text', () async {
      // Arrange
      chaos.addMockRule(path: '/v1/profile', body: '{"name": "Test"}');

      // Act
      final response = await dio.get<String>('/v1/profile');

      // Assert
      expect(response.data, '{"name": "Test"}');
    });

    test('should give bytes and streams as asked', () async {
      // Arrange
      chaos.addMockRule(path: '/v1/profile', body: '{"a":1}');

      // Act
      final bytes = await dio.get<List<int>>(
        '/v1/profile',
        options: Options(responseType: ResponseType.bytes),
      );
      final stream = await dio.get<ResponseBody>(
        '/v1/profile',
        options: Options(responseType: ResponseType.stream),
      );

      // Assert
      expect(bytes.data, '{"a":1}'.codeUnits);
      expect(
        (await stream.data!.stream.toList()).expand((chunk) => chunk),
        '{"a":1}'.codeUnits,
      );
    });

    test('should fail with a text body when text is asked for', () async {
      // Arrange
      chaos.setGlobalFault(DebugNetworkFault.serverError);

      // Act
      Object? data;
      try {
        await dio.get<String>('/v1/profile');
      } on DioException catch (error) {
        data = error.response?.data;
      }

      // Assert
      expect(data, '{"message":"Debug network chaos: 500"}');
    });

    test('should fail a mocked 304 as Dio fails a real one', () async {
      // Arrange
      chaos.addMockRule(path: '/v1/profile', statusCode: 304);

      // Act
      final request = dio.get<Object?>('/v1/profile');

      // Assert
      await expectLater(request, throwsA(isA<DioException>()));
    });
  });

  group('the capture keeps what the app adds and what chaos decides now', () {
    test(
      'should keep a request id the app adds in its own interceptor',
      () async {
        // Arrange
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              options.headers['x-request-id'] = 'req-42';
              handler.next(options);
            },
          ),
        );

        // Act
        await dio.get<Object?>('/v1/profile');

        // Assert
        expect(networkLog.calls.single.requestId, 'req-42');
      },
    );

    test('should not inject a fault turned off during the delay', () async {
      // Arrange
      chaos
        ..setLatency(const Duration(milliseconds: 50))
        ..setGlobalFault(DebugNetworkFault.offline);

      // Act
      final request = dio.get<Object?>('/v1/profile');
      // Once the delay has begun.
      await Future<void>.delayed(const Duration(milliseconds: 10));
      chaos.reset();
      final response = await request;

      // Assert
      expect(response.statusCode, 200);
      // The delay did happen.
      expect(networkLog.calls.single.injectedFault, 'Delay 50 ms');
    });
  });
}

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter({required this.body});

  String body;
  Object? error;
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    if (error case final failure?) throw failure;
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
