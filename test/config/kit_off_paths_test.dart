import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock/app/mock_app_fixtures.dart';

// What the kit does while it is off (`DebugKitRuntime.isEnabledOverride`):
// the closest a test gets to a release build, where `DebugKit.isEnabled`
// is a false constant. Everything that reads `DebugKitRuntime` turns off:
// the mocks, the configuration, and the capture and chaos interceptors.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mockConfig = DevMockConfig(
    source: DevMockSource.map(testShopMocks),
    enabledByDefault: true,
  );

  DevScopeConfig kitConfig({
    Talker? talker,
    DevMockConfig? mocks,
    Set<String> hiddenModuleIds = const {},
  }) => DevScopeConfig(
    talker: talker ?? Talker(settings: TalkerSettings(useConsoleLogs: false)),
    opensOnShake: false,
    hiddenModuleIds: hiddenModuleIds,
    mocks: mocks,
  );

  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DevScope.reset();
  });

  group('the mocks stay off while the kit is off', () {
    test('should not read the mocks given to configure', () async {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;

      // Act
      DevScope.configure(kitConfig(mocks: mockConfig));
      await DevMocks.instance.ready;

      // Assert
      expect(DevMocks.instance.isConfigured, isFalse);
      expect(DevMocks.instance.engine, isNull);
      expect(DevMocks.instance.loadState, DevMocksLoadState.idle);
    });

    test('should let every call reach the network', () async {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      DevScope.configure(kitConfig(mocks: mockConfig));
      await DevMocks.instance.ready;
      final adapter = FakeNetworkAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = adapter
        ..interceptors.addAll(DevScope.dioInterceptors());

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(response.data, {'real': true});
      expect(adapter.requestCount, 1);
    });

    test('should ignore every change once the kit turns off', () async {
      // Arrange
      final mocks = DevMocks.forTest();
      addTearDown(mocks.reset);
      await mocks.configure(mockConfig);
      final request = DevMockRequest(method: 'GET', path: '/v1/products');
      DebugKitRuntime.isEnabledOverride = false;

      // Act
      mocks.disable();
      mocks.activateScenario('server_down');
      mocks.clearForcedResponses();
      mocks.resetState();
      // An unknown response throws while the kit is on; off, it is ignored.
      mocks.forceResponse('nope', 'nothing');
      await mocks.reload();

      // Assert
      expect(mocks.isEnabled, isTrue);
      expect(mocks.isActive, isFalse);
      expect(mocks.handle(request), isNull);
      expect(mocks.activeScenario, isNull);
      expect(mocks.forcedResponses, isEmpty);
      expect(mocks.loadState, DevMocksLoadState.ready);
    });

    test('should serve again once the kit is back on', () async {
      // Arrange
      final mocks = DevMocks.forTest();
      addTearDown(mocks.reset);
      await mocks.configure(mockConfig);
      final request = DevMockRequest(method: 'GET', path: '/v1/products');
      DebugKitRuntime.isEnabledOverride = false;
      final whileOff = mocks.handle(request);

      // Act
      DebugKitRuntime.isEnabledOverride = null;
      final whileOn = mocks.handle(request);

      // Assert
      expect(whileOff, isNull);
      expect(whileOn?.label, 'products.list/ok');
    });
  });

  group('the network tools stay off while the kit is off', () {
    test('should neither record nor inject faults', () async {
      // Arrange
      DevScope.configure(kitConfig());
      DebugNetworkChaos.instance.setGlobalFault(DebugNetworkFault.offline);
      DebugKitRuntime.isEnabledOverride = false;
      final adapter = FakeNetworkAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'))
        ..httpClientAdapter = adapter
        ..interceptors.addAll([
          DebugNetworkCaptureInterceptor(),
          DebugNetworkChaosInterceptor(),
        ]);

      // Act
      final response = await dio.get<Object?>('/v1/products');

      // Assert
      expect(response.data, {'real': true});
      expect(adapter.requestCount, 1);
      expect(DebugNetworkLog.instance.calls, isEmpty);
    });
  });

  group('the configuration while the kit is off', () {
    test('should hide nothing and keep no mocks', () {
      // Arrange
      DevScope.configure(
        kitConfig(mocks: mockConfig, hiddenModuleIds: const {'timeline'}),
      );

      // Act
      DebugKitRuntime.isEnabledOverride = false;

      // Assert
      expect(DebugKitRuntime.isHidden(DebugBuiltInModuleIds.timeline), isFalse);
      expect(DevScope.config.hiddenModuleIds, isEmpty);
      expect(DevScope.config.mocks, isNull);
    });

    test('should give the app Talker back when the kit is on again', () {
      // Arrange
      final appTalker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DevScope.configure(kitConfig(talker: appTalker));

      // Act
      DebugKitRuntime.isEnabledOverride = false;
      final whileOff = DevScope.talker;
      final offAgain = DevScope.talker;
      DebugKitRuntime.isEnabledOverride = null;
      final whileOn = DevScope.talker;

      // Assert
      expect(whileOff, isNot(same(appTalker)));
      expect(offAgain, same(whileOff));
      expect(whileOn, same(appTalker));
    });
  });

  group('the logger runs while the kit is off', () {
    test('should still send to app sinks but not to the panel', () {
      // Arrange
      final appTalker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DevScope.configure(kitConfig(talker: appTalker));
      final records = <DevLogRecord>[];
      final sinks = [DevCallbackSink(records.add), const DevPanelSink()];
      DevLogger.configure(DevLoggerConfig(sinks: sinks));
      DebugKitRuntime.isEnabledOverride = false;

      // Act
      const DevLogger('checkout').warning('Card declined', fields: {'pin': 12});

      // Assert
      expect(records.single.maskedMessage, 'Card declined');
      expect(records.single.maskedFields, {'pin': '(redacted)'});
      expect(appTalker.history, isEmpty);
      expect(DevScope.talker.history, isEmpty);
    });
  });
}
