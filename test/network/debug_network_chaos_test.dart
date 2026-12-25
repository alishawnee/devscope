import 'dart:math';
import 'dart:typed_data';

import 'package:devscope/src/network/capture/debug_request_extras.dart';
import 'package:devscope/src/network/chaos/debug_endpoint_rule.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos_interceptor.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos_settings.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/chaos/debug_network_preset.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugNetworkChaos holds the injected delay, fault and rules', () {
    test('should start with the chaos off', () {
      // Arrange
      final chaos = DebugNetworkChaos();

      // Act
      final settings = chaos.settings;

      // Assert
      expect(settings.isActive, isFalse);
    });

    test('should turn on and notify when a latency is set', () {
      // Arrange
      final chaos = DebugNetworkChaos();
      var notificationCount = 0;
      chaos.addListener(() => notificationCount++);

      // Act
      chaos.setLatency(const Duration(seconds: 2));

      // Assert
      expect(chaos.settings.isActive, isTrue);
      expect(notificationCount, 1);
    });

    test('should give each added rule its own id', () {
      // Arrange
      final chaos = DebugNetworkChaos();

      // Act
      chaos
        ..addRule(path: '/v1/a', fault: DebugNetworkFault.offline)
        ..addRule(path: '/v1/b', fault: DebugNetworkFault.timeout);

      // Assert
      final ruleIds = chaos.settings.rules.map((rule) => rule.id).toSet();
      expect(ruleIds, hasLength(2));
    });

    test('should remove only the rule with the given id', () {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..addRule(path: '/v1/a', fault: DebugNetworkFault.offline)
        ..addRule(path: '/v1/b', fault: DebugNetworkFault.timeout);
      final firstRuleId = chaos.settings.rules.first.id;

      // Act
      chaos.removeRule(firstRuleId);

      // Assert
      expect(chaos.settings.rules.single.pathContains, '/v1/b');
    });

    test('should turn everything off when reset', () {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..setLatency(const Duration(seconds: 5))
        ..setGlobalFault(DebugNetworkFault.serverError)
        ..addRule(path: '/v1/a', fault: DebugNetworkFault.offline);

      // Act
      chaos.reset();

      // Assert
      expect(chaos.settings.isActive, isFalse);
    });

    test('should refuse a rule with an empty path', () {
      // Arrange
      final chaos = DebugNetworkChaos();

      // Act
      void addEmptyRule() =>
          chaos.addRule(path: '  ', fault: DebugNetworkFault.offline);

      // Assert
      expect(addEmptyRule, throwsArgumentError);
      expect(chaos.settings.rules, isEmpty);
    });

    test('should refuse a mock answer without its status and body', () {
      // Arrange
      final chaos = DebugNetworkChaos();

      // Act
      void addMockAsFault() =>
          chaos.addRule(path: '/v1/a', fault: DebugNetworkFault.mockResponse);

      // Assert
      expect(addMockAsFault, throwsArgumentError);
    });

    test('should answer a mock rule with its status and body', () {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..addMockRule(path: '/v1/a', statusCode: 201, body: '{}');

      // Act
      final rule = chaos.settings.ruleFor(
        Uri.parse('https://api.example.com/v1/a'),
      );

      // Assert
      expect(rule?.fault, DebugNetworkFault.mockResponse);
      expect(rule?.mockStatusCode, 201);
    });
  });

  group('a preset sets the network in one call', () {
    for (final preset in DebugNetworkPreset.values) {
      test('should replace the delay and faults with $preset', () {
        // Arrange
        final chaos = DebugNetworkChaos()
          ..setLatency(const Duration(seconds: 15))
          ..setGlobalFault(DebugNetworkFault.serverError)
          ..setDropRate(0.5);

        // Act
        chaos.applyPreset(preset);

        // Assert
        expect(chaos.settings.preset, preset);
        expect(chaos.settings.isActive, preset != DebugNetworkPreset.normal);
        expect(
          DebugNetworkChaosSettings.latencyChoices,
          contains(chaos.settings.latency),
        );
        expect(
          DebugNetworkChaosSettings.dropRateChoices,
          contains(chaos.settings.dropRate),
        );
      });
    }

    test('should keep the rules and an armed session expiry', () {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..addRule(path: '/v1/a', fault: DebugNetworkFault.timeout)
        ..armSessionExpiry();

      // Act
      chaos.applyPreset(DebugNetworkPreset.normal);

      // Assert
      expect(chaos.settings.rules, hasLength(1));
      expect(chaos.settings.isSessionExpiryArmed, isTrue);
    });

    test('should be no preset once a part of it is changed', () {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..applyPreset(DebugNetworkPreset.unstable);

      // Act
      chaos.setLatency(const Duration(seconds: 5));

      // Assert
      expect(chaos.settings.preset, isNull);
      expect(chaos.settings.dropRate, DebugNetworkPreset.unstable.dropRate);
    });
  });

  group('the drop rate loses some requests', () {
    for (final rate in [-0.1, 1.1, double.nan]) {
      test('should refuse the rate $rate', () {
        final chaos = DebugNetworkChaos();

        expect(() => chaos.setDropRate(rate), throwsArgumentError);
      });
    }

    test('should lose about its share and send the others', () async {
      // Arrange
      final chaos = DebugNetworkChaos(random: Random(1))..setDropRate(0.3);
      final adapter = _OkHttpClientAdapter();
      final dio = _dioWith(chaos, adapter);
      var lostCount = 0;

      // Act
      for (var i = 0; i < 200; i++) {
        try {
          await dio.get<Object?>('/v1/profile');
        } on DioException catch (error) {
          expect(error.type, DioExceptionType.connectionError);
          lostCount++;
        }
      }

      // Assert
      expect(lostCount, inInclusiveRange(40, 80));
      expect(adapter.requestCount, 200 - lostCount);
    });

    test('should let a rule and the global fault win', () async {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..setDropRate(1)
        ..addMockRule(path: '/v1/mocked', body: '{"ok": true}');
      final adapter = _OkHttpClientAdapter();
      final dio = _dioWith(chaos, adapter);

      // Act
      final mocked = await dio.get<Object?>('/v1/mocked');
      chaos.setGlobalFault(DebugNetworkFault.serverError);

      // Assert
      expect(mocked.data, {'ok': true});
      await expectLater(
        dio.get<Object?>('/v1/profile'),
        throwsA(
          isA<DioException>().having(
            (error) => error.response?.statusCode,
            'status',
            500,
          ),
        ),
      );
      expect(adapter.requestCount, 0);
    });
  });

  test('should not touch the read of the mocks', () async {
    // Arrange
    final chaos = DebugNetworkChaos()
      ..applyPreset(DebugNetworkPreset.noNetwork);
    final adapter = _OkHttpClientAdapter();

    // Act
    final response = await _dioWith(chaos, adapter).get<Object?>(
      '/__dev/mocks',
      options: Options(extra: {DebugRequestExtras.skipMocksKey: true}),
    );

    // Assert
    expect(response.statusCode, 200);
    expect(adapter.requestCount, 1);
  });

  group('the delay behaves as a slow server', () {
    test('should fail once the receive timeout passes', () async {
      // Arrange
      final chaos = DebugNetworkChaos()..setLatency(const Duration(minutes: 1));
      final adapter = _OkHttpClientAdapter();
      final dio = _dioWith(chaos, adapter)
        ..options.receiveTimeout = const Duration(milliseconds: 20);

      // Act
      final request = dio
          .get<Object?>('/v1/profile')
          .timeout(const Duration(seconds: 5));

      // Assert
      await expectLater(
        request,
        throwsA(
          isA<DioException>().having(
            (error) => error.type,
            'type',
            DioExceptionType.receiveTimeout,
          ),
        ),
      );
      expect(adapter.requestCount, 0);
    });

    test('should answer when the delay is within the timeout', () async {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..setLatency(const Duration(milliseconds: 10));
      final dio = _dioWith(chaos, _OkHttpClientAdapter())
        ..options.receiveTimeout = const Duration(seconds: 5);

      // Act
      final response = await dio.get<Object?>('/v1/profile');

      // Assert
      expect(response.statusCode, 200);
    });

    test('should keep the session expiry when the call is cancelled', () async {
      // Arrange
      final chaos = DebugNetworkChaos()
        ..setLatency(const Duration(milliseconds: 20))
        ..armSessionExpiry();
      final dio = _dioWith(chaos, _OkHttpClientAdapter())
        ..options.headers['Authorization'] = 'Bearer abc';
      final cancelToken = CancelToken();
      final cancelled = expectLater(
        dio.get<Object?>('/v1/search', cancelToken: cancelToken),
        throwsA(isA<DioException>()),
      );

      // Act
      cancelToken.cancel();
      await cancelled;
      await Future<void>.delayed(const Duration(milliseconds: 60));

      // Assert
      expect(chaos.settings.isSessionExpiryArmed, isTrue);
    });
  });

  group('a rule made from a captured call answers its path only', () {
    test('should match the exact path and not the paths below it', () {
      // Arrange
      const rule = DebugEndpointRule(
        id: 1,
        pathContains: '/v1/accounts',
        fault: DebugNetworkFault.mockResponse,
        isExactPath: true,
      );

      // Act
      final matchesOwnPath = rule.matches(
        Uri.parse('https://api.example.com/v1/accounts'),
      );
      final matchesPathBelow = rule.matches(
        Uri.parse('https://api.example.com/v1/accounts/42/transactions'),
      );

      // Assert
      expect(matchesOwnPath, isTrue);
      expect(matchesPathBelow, isFalse);
    });
  });

  group('DebugEndpointRule reads escaped paths', () {
    for (final (wanted, isExpected) in [
      ('/ملف', true),
      ('/%D9%85%D9%84%D9%81', true),
      ('my file', true),
      ('/صورة', false),
    ]) {
      test('should ${isExpected ? '' : 'not '}match $wanted', () {
        // Arrange
        final rule = DebugEndpointRule(
          id: 1,
          pathContains: wanted,
          fault: DebugNetworkFault.offline,
        );

        // Act
        final isMatch = rule.matches(
          Uri.parse('https://api.example.com/v1/ملف/my file'),
        );

        // Assert
        expect(isMatch, isExpected);
      });
    }
  });

  group('DebugEndpointRule picks its requests by path', () {
    for (final (path, isExpected) in [
      ('/v1/accounts', true),
      ('/v1/accounts/42/transactions', true),
      ('/v2/cards', false),
    ]) {
      test('should match $path: $isExpected', () {
        // Arrange
        const rule = DebugEndpointRule(
          id: 1,
          pathContains: '/accounts',
          fault: DebugNetworkFault.offline,
        );

        // Act
        final isMatch = rule.matches(Uri.parse('https://api.example.com$path'));

        // Assert
        expect(isMatch, isExpected);
      });
    }

    test('should match nothing with an empty path', () {
      // Arrange
      const rule = DebugEndpointRule(
        id: 1,
        pathContains: '',
        fault: DebugNetworkFault.offline,
      );

      // Act
      final isMatch = rule.matches(Uri.parse('https://api.example.com/v1'));

      // Assert
      expect(isMatch, isFalse);
    });

    test('should name a mock rule by its status', () {
      // Arrange
      const rule = DebugEndpointRule(
        id: 1,
        pathContains: '/v1/a',
        fault: DebugNetworkFault.mockResponse,
        mockStatusCode: 404,
      );

      // Act
      final summary = rule.summary;

      // Assert
      expect(summary, 'Mock 404');
      expect(rule.pathDescription, 'Path contains /v1/a');
    });
  });

  group('the chaos interceptor never leaves a request hanging', () {
    test('should send the request on when a rule throws', () async {
      // Arrange
      final adapter = _OkHttpClientAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = adapter
        ..interceptors.add(DebugNetworkChaosInterceptor(chaos: _BrokenChaos()));

      // Act
      final request = dio.get<Object?>('/v1/profile');
      final response = await request.timeout(const Duration(seconds: 5));

      // Assert
      expect(response.statusCode, 200);
      expect(adapter.requestCount, 1);
    });
  });
}

Dio _dioWith(DebugNetworkChaos chaos, HttpClientAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'https://api.example.com'))
      ..httpClientAdapter = adapter
      ..interceptors.add(DebugNetworkChaosInterceptor(chaos: chaos));

/// Chaos whose settings cannot be read, like a rule that throws.
class _BrokenChaos extends DebugNetworkChaos {
  @override
  DebugNetworkChaosSettings get settings => throw StateError('broken rule');
}

class _OkHttpClientAdapter implements HttpClientAdapter {
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
