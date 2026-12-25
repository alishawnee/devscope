import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/modules/configured_debug_modules.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_app_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const config = DevMockConfig(source: DevMockSource.map(testShopMocks));

  DevScopeConfig kitConfig({
    DevMockConfig? mocks,
    Set<String> hiddenModuleIds = const {},
  }) => DevScopeConfig(
    talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
    opensOnShake: false,
    hiddenModuleIds: hiddenModuleIds,
    mocks: mocks,
  );

  Set<String> panelModuleIds() => {
    for (final module in DebugPanelModules.registry.modules) module.id,
  };

  tearDown(DevScope.reset);

  group('DevScope wires the mocks from DevScopeConfig.mocks', () {
    test('should always add the mock interceptor last', () {
      // Arrange
      DevScope.configure(kitConfig());
      final withoutMocks = DevScope.dioInterceptors();

      // Act
      DevScope.configure(kitConfig(mocks: config));
      final withMocks = DevScope.dioInterceptors();

      // Assert
      expect(withoutMocks, hasLength(3));
      expect(withMocks, hasLength(3));
      expect(withMocks[1], isA<DebugNetworkChaosInterceptor>());
      expect(withoutMocks.last, isA<DevMockInterceptor>());
      expect(withMocks.last, isA<DevMockInterceptor>());
    });

    test('should mock through interceptors built before the mocks', () async {
      // Arrange
      DevScope.configure(kitConfig());
      final adapter = FakeNetworkAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = adapter
        ..interceptors.addAll(DevScope.dioInterceptors());
      final before = await dio.get<Object?>('/v1/products');

      // Act
      await DevMocks.instance.configure(
        const DevMockConfig(
          source: DevMockSource.map(testShopMocks),
          enabledByDefault: true,
        ),
      );
      final after = await dio.get<Object?>('/v1/products');

      // Assert
      expect(before.data, {'real': true});
      expect(after.data, {
        'items': [
          {'id': 1},
        ],
      });
      expect(adapter.requestCount, 1);
    });

    test('should show the Mocks tool only when mocks are configured', () async {
      // Arrange
      DevScope.configure(kitConfig());
      final idsWithout = panelModuleIds();

      // Act
      DevScope.configure(kitConfig(mocks: config));
      await DevMocks.instance.ready;

      // Assert
      expect(idsWithout, isNot(contains('mocks')));
      expect(panelModuleIds(), contains('mocks'));
      expect(DevMocks.instance.loadState, DevMocksLoadState.ready);
      expect(DevMocks.instance.isEnabled, isFalse);
    });

    test('should drop the mocks on reset', () async {
      // Arrange
      DevScope.configure(kitConfig(mocks: config));
      await DevMocks.instance.ready;
      DevMocks.instance.enable();

      // Act
      DevScope.reset();

      // Assert
      expect(DevMocks.instance.isConfigured, isFalse);
      expect(DevMocks.instance.isEnabled, isFalse);
      expect(DevMocks.instance.engine, isNull);
      expect(DevMocks.instance.loadState, DevMocksLoadState.idle);
      // The mock interceptor stays: it passes requests on until configured.
      expect(DevScope.dioInterceptors(), hasLength(3));
    });

    test('should mock nothing and hide the tool when it is hidden', () async {
      // Arrange
      DevScope.configure(
        kitConfig(
          mocks: const DevMockConfig(
            source: DevMockSource.map(testShopMocks),
            enabledByDefault: true,
          ),
          hiddenModuleIds: {'mocks'},
        ),
      );
      await DevMocks.instance.ready;
      final adapter = FakeNetworkAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = adapter
        ..interceptors.addAll(DevScope.dioInterceptors());

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(DevMocks.instance.isActive, isFalse);
      expect(panelModuleIds(), isNot(contains('mocks')));
      expect(adapter.requestCount, 1);
      expect(response.data, {'real': true});
    });
  });

  group('DevMocks without the panel', () {
    late DevMocks mocks;

    setUp(() => mocks = DevMocks.forTest());
    tearDown(() => mocks.reset());

    test('should serve requests once configured and switched on', () async {
      // Arrange
      await mocks.configure(config);
      final request = DevMockRequest(method: 'GET', path: '/v1/products');
      final whileOff = mocks.handle(request);

      // Act
      mocks.enable();
      final whileOn = mocks.handle(request);

      // Assert
      expect(whileOff, isNull);
      expect(whileOn?.label, 'products.list/ok');
      expect(mocks.recentEvents, hasLength(1));
    });

    test('should do nothing when the kit is off', () async {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      addTearDown(() => DebugKitRuntime.isEnabledOverride = null);

      // Act
      await mocks.configure(config);

      // Assert
      expect(mocks.isConfigured, isFalse);
      expect(mocks.engine, isNull);
      expect(DevMocks.dioInterceptor(mocks: mocks), isA<DevMockInterceptor>());
    });

    test('should report a source that cannot be read, masked', () async {
      // Arrange
      final source = _FailingSource('no mocks for +9647701234567');

      // Act
      await mocks.configure(DevMockConfig(source: source));

      // Assert
      expect(mocks.loadState, DevMocksLoadState.failed);
      expect(mocks.loadError, isNot(contains('9647701234567')));
      expect(mocks.engine, isNull);
    });

    test('should start the initial scenario', () async {
      // Arrange

      // Act
      await mocks.configure(
        const DevMockConfig(
          source: DevMockSource.map(testShopMocks),
          initialScenario: 'Server down',
        ),
      );

      // Assert
      expect(mocks.activeScenario?.id, 'server_down');
      expect(mocks.forcedResponseFor('products.list'), 'server_error');
    });

    test('should keep forced responses and state on reload', () async {
      // Arrange
      await mocks.configure(config);
      mocks.forceResponse('products.list', 'empty');

      // Act
      await mocks.reload();

      // Assert
      expect(mocks.forcedResponseFor('products.list'), 'empty');
      expect(mocks.loadState, DevMocksLoadState.ready);
    });

    test('should reset forced responses and state', () async {
      // Arrange
      await mocks.configure(config);
      mocks
        ..enable()
        ..forceResponse('products.list', 'empty');

      // Act
      mocks
        ..clearForcedResponses()
        ..resetState();

      // Assert
      expect(mocks.forcedResponseFor('products.list'), isNull);
      expect(mocks.forcedResponses, isEmpty);
    });

    test('should throw for an unknown response', () async {
      // Arrange
      await mocks.configure(config);

      // Act
      void forceUnknown() => mocks.forceResponse('products.list', 'nope');

      // Assert
      expect(forceUnknown, throwsArgumentError);
    });
  });

  group('DevMocks keeps the choices with persistSelection', () {
    test('should restore the switch, scenario and forces', () async {
      // Arrange
      final file = MemoryTextFile();
      const persisted = DevMockConfig(
        source: DevMockSource.map(testShopMocks),
        persistSelection: true,
      );
      final first = DevMocks.forTest(selectionFile: file);
      await first.configure(persisted);
      first
        ..enable()
        ..activateScenario('server_down')
        ..forceResponse('orders.create', 'created');
      await Future<void>.delayed(Duration.zero);

      // Act
      final second = DevMocks.forTest(selectionFile: file);
      await second.configure(persisted);

      // Assert
      expect(jsonDecode(file.text!), containsPair('enabled', true));
      expect(second.isEnabled, isTrue);
      expect(second.activeScenario?.id, 'server_down');
      expect(second.forcedResponseFor('orders.create'), 'created');
      first.reset();
      second.reset();
    });

    test('should keep a switch set while the mocks are read', () async {
      // Arrange
      final file = MemoryTextFile()
        ..text = '{"enabled": false, "scenario": "server_down"}';
      final mocks = DevMocks.forTest(selectionFile: file);
      addTearDown(mocks.reset);
      final reading = mocks.configure(
        const DevMockConfig(
          source: DevMockSource.map(testShopMocks),
          persistSelection: true,
        ),
      );

      // Act
      mocks.enable();
      await reading;
      await Future<void>.delayed(Duration.zero);

      // Assert
      expect(mocks.isEnabled, isTrue);
      expect(mocks.activeScenario?.id, 'server_down');
      expect(jsonDecode(file.text!), {
        'enabled': true,
        'scenario': 'server_down',
        'forced': <String, Object?>{},
      });
    });

    test('should delete the kept choices', () async {
      // Arrange
      final file = MemoryTextFile();
      final mocks = DevMocks.forTest(selectionFile: file);
      addTearDown(mocks.reset);
      await mocks.configure(
        const DevMockConfig(
          source: DevMockSource.map(testShopMocks),
          persistSelection: true,
        ),
      );
      mocks.enable();
      await Future<void>.delayed(Duration.zero);

      // Act
      await mocks.clearPersistedSelection();

      // Assert
      expect(file.text, isNull);
    });

    test('should delete the kept choices file on clearPersistedData', () async {
      // Arrange
      final directory = Directory.systemTemp.createTempSync('dev_mocks_');
      addTearDown(() => directory.deleteSync(recursive: true));
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => directory.path,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final kept = File('${directory.path}/${DevMocks.selectionFileName}')
        ..writeAsStringSync('{"enabled": true}');
      DevScope.configure(kitConfig());

      // Act
      await DevScope.clearPersistedData();

      // Assert
      expect(kept.existsSync(), isFalse);
    });

    test('should apply the kept choices when reloaded meanwhile', () async {
      // Arrange
      final file = _HeldTextFile()
        ..text = '{"enabled": true, "scenario": "server_down"}';
      final mocks = DevMocks.forTest(selectionFile: file);
      addTearDown(mocks.reset);
      final first = mocks.configure(
        const DevMockConfig(
          source: DevMockSource.map(testShopMocks),
          persistSelection: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      // Act
      final reloaded = mocks.reload();
      file.release();
      await (first, reloaded).wait;

      // Assert
      expect(mocks.loadState, DevMocksLoadState.ready);
      expect(mocks.isEnabled, isTrue);
      expect(mocks.activeScenario?.id, 'server_down');
    });

    test('should leave a second configuration alone', () async {
      // Arrange
      final file = _HeldTextFile()..text = '{"enabled": true}';
      final mocks = DevMocks.forTest(selectionFile: file);
      addTearDown(mocks.reset);
      final first = mocks.configure(
        const DevMockConfig(
          source: DevMockSource.map(testShopMocks),
          persistSelection: true,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      // Act
      await mocks.configure(config);
      file.release();
      await first;

      // Assert
      expect(mocks.isEnabled, isFalse);
    });

    test('should keep nothing without persistSelection', () async {
      // Arrange
      final file = MemoryTextFile();
      final mocks = DevMocks.forTest(selectionFile: file);
      await mocks.configure(config);

      // Act
      mocks.enable();
      await Future<void>.delayed(Duration.zero);

      // Assert
      expect(file.text, isNull);
      mocks.reset();
    });
  });
}

/// A text file whose text arrives only on [release].
class _HeldTextFile extends MemoryTextFile {
  final Completer<void> _released = Completer<void>();

  void release() => _released.complete();

  @override
  Future<String?> read() async {
    await _released.future;
    return text;
  }
}

class _FailingSource extends DevMockSource {
  const _FailingSource(this.message);

  final String message;

  @override
  String get description => 'A failing source';

  @override
  Future<Map<String, String>> read() async => throw StateError(message);
}
