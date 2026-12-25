import 'dart:async';
import 'dart:convert';

import 'package:devscope/devscope.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_app_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DevMockSource.map and .generated give their files', () {
    test('should give a copy of the map', () async {
      // Arrange
      const source = DevMockSource.map(testShopMocks);

      // Act
      final files = await source.read();
      files.clear();

      // Assert
      expect(await source.read(), testShopMocks);
      expect(source.description, contains('${testShopMocks.length}'));
    });

    test('should read a generated map into a valid set', () async {
      // Arrange
      const source = DevMockSource.generated(testShopMocks);

      // Act
      final set = DevMockSet.load(await source.read());

      // Assert
      expect(set.hasErrors, isFalse);
      expect(set.endpoints, hasLength(4));
      expect(source.description, startsWith('Generated'));
    });
  });

  group('DevMockSource.assets reads the folder from the asset bundle', () {
    test('should read every asset under the folder, and only those', () async {
      // Arrange
      final bundle = _FakeAssetBundle({
        for (final MapEntry(:key, :value) in testShopMocks.entries)
          'mocks/$key': value,
        'assets/logo.txt': 'not a mock',
      });
      final source = DevMockSource.assets('mocks', bundle: bundle);

      // Act
      final files = await source.read();
      final set = DevMockSet.load(files);

      // Assert
      expect(files.keys, everyElement(startsWith('mocks/')));
      expect(files, hasLength(testShopMocks.length));
      expect(set.root, 'mocks/');
      expect(set.hasErrors, isFalse);
      expect(source.description, 'Assets in mocks/');
    });

    test('should fail with a fix when no asset is under the folder', () {
      // Arrange
      final bundle = _FakeAssetBundle({'assets/logo.txt': 'not a mock'});
      final source = DevMockSource.assets('mocks/', bundle: bundle);

      // Act
      final reading = source.read();

      // Assert
      expect(
        reading,
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('assets:'),
          ),
        ),
      );
    });
  });

  group('DevMockSource.url reads the files a mock server gives', () {
    Dio dioAnswering(String body) =>
        Dio()..httpClientAdapter = FakeNetworkAdapter(body: body);

    test('should read a files object', () async {
      // Arrange
      final source = DevMockSource.url(
        'http://127.0.0.1:8080/__dev/mocks',
        dio: dioAnswering(jsonEncode({'files': testShopMocks})),
      );

      // Act
      final files = await source.read();

      // Assert
      expect(files, testShopMocks);
      expect(source.description, contains('127.0.0.1:8080'));
    });

    test('should read a plain map of path to content', () async {
      // Arrange
      final source = DevMockSource.url(
        'http://127.0.0.1:8080/__dev/mocks',
        dio: dioAnswering(jsonEncode(testShopMocks)),
      );

      // Act
      final files = await source.read();

      // Assert
      expect(files, testShopMocks);
    });

    test('should send the given headers, the admin token too', () async {
      // Arrange
      final adapter = FakeNetworkAdapter(body: jsonEncode(testShopMocks));
      final source = DevMockSource.url(
        'http://192.168.1.20:8080/__dev/mocks',
        dio: Dio()..httpClientAdapter = adapter,
        headers: const {'X-Dev-Admin-Token': 'secret-token'},
      );

      // Act
      final files = await source.read();

      // Assert
      expect(files, testShopMocks);
      expect(adapter.lastHeaders['X-Dev-Admin-Token'], 'secret-token');
    });

    test('should send no admin token when no header is given', () async {
      // Arrange
      final adapter = FakeNetworkAdapter(body: jsonEncode(testShopMocks));
      final source = DevMockSource.url(
        'http://127.0.0.1:8080/__dev/mocks',
        dio: Dio()..httpClientAdapter = adapter,
      );

      // Act
      await source.read();

      // Assert
      expect(adapter.lastHeaders.containsKey('X-Dev-Admin-Token'), isFalse);
    });

    test('should fail on an answer that holds no files', () {
      // Arrange
      final source = DevMockSource.url(
        'http://127.0.0.1:8080/__dev/mocks',
        dio: dioAnswering('[1, 2]'),
      );

      // Act
      final reading = source.read();

      // Assert
      expect(reading, throwsFormatException);
    });

    test('should fail once the server takes longer than the timeout', () {
      // Arrange
      final source = DevMockSource.url(
        'http://192.0.2.1:8080/__dev/mocks',
        dio: Dio()..httpClientAdapter = _SilentAdapter(),
        timeout: const Duration(milliseconds: 30),
      );

      // Act
      final reading = source.read();

      // Assert
      expect(
        reading,
        throwsA(
          isA<TimeoutException>().having(
            (exception) => exception.message,
            'message',
            contains('did not answer within 30 ms'),
          ),
        ),
      );
    });

    test('should not wait for its own mocks when the app Dio carries the '
        'mock interceptor', () async {
      // Arrange
      final mocks = DevMocks.forTest();
      addTearDown(mocks.reset);
      final adapter = FakeNetworkAdapter(body: jsonEncode(testShopMocks));
      final appDio = Dio()
        ..httpClientAdapter = adapter
        ..interceptors.add(DevMockInterceptor(mocks: mocks));

      // Act
      await mocks
          .configure(
            DevMockConfig(
              source: DevMockSource.url(
                'http://127.0.0.1:8080/__dev/mocks',
                dio: appDio,
              ),
              enabledByDefault: true,
              readyTimeout: const Duration(minutes: 1),
            ),
          )
          .timeout(const Duration(seconds: 5));

      // Assert
      expect(mocks.loadState, DevMocksLoadState.ready);
      expect(mocks.isActive, isTrue);
      expect(adapter.requestCount, 1);
    });

    test('should show a server that does not answer as a load error', () async {
      // Arrange
      final mocks = DevMocks.forTest();
      addTearDown(mocks.reset);

      // Act
      await mocks.configure(
        DevMockConfig(
          source: DevMockSource.url(
            'http://192.0.2.1:8080/__dev/mocks',
            dio: Dio()..httpClientAdapter = _SilentAdapter(),
            timeout: const Duration(milliseconds: 30),
          ),
          enabledByDefault: true,
        ),
      );

      // Assert
      expect(mocks.loadState, DevMocksLoadState.failed);
      expect(mocks.loadError, contains('did not answer'));
      expect(mocks.isActive, isFalse);
    });
  });
}

/// Never answers.
class _SilentAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => Completer<ResponseBody>().future;

  @override
  void close({bool force = false}) {}
}

/// An asset bundle over [files], with the binary asset manifest Flutter
/// builds.
class _FakeAssetBundle extends AssetBundle {
  _FakeAssetBundle(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        for (final path in files.keys)
          path: [
            {'asset': path},
          ],
      })!;
    }
    final text = files[key];
    if (text == null) throw StateError('No asset $key');
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(text)));
  }

  @override
  Future<T> loadStructuredData<T>(
    String key,
    Future<T> Function(String value) parser,
  ) async => parser(await loadString(key));
}
