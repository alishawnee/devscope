import 'dart:io';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/crashes/debug_crash_reporter.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/crashes/debug_crashes_startup.dart';
import 'package:devscope/src/modules/built_in_debug_modules.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/performance/debug_performance_metrics.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:devscope/src/timeline/debug_timeline_recorder.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(DevScope.reset);

  void configureHiding(Set<String> hiddenModuleIds) {
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        hiddenModuleIds: hiddenModuleIds,
      ),
    );
  }

  Dio dioWithKit() {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
    dio.httpClientAdapter = _OkHttpClientAdapter();
    dio.interceptors.addAll(DevScope.dioInterceptors());
    return dio;
  }

  group('the recorder ids name built-in tools', () {
    test('should name a built-in tool with each id', () {
      // Arrange
      final builtInIds = {
        for (final module in builtInDebugModules()) module.id,
      };

      // Act
      const recorderIds = [
        DebugBuiltInModuleIds.timeline,
        DebugBuiltInModuleIds.performance,
        DebugBuiltInModuleIds.crashes,
        DebugBuiltInModuleIds.networkInspector,
        DebugBuiltInModuleIds.networkChaos,
      ];

      // Assert
      expect(builtInIds, containsAll(recorderIds));
    });
  });

  group('a hidden tool does not run its recorder', () {
    test('should start the recorders with the default config', () {
      // Arrange

      // Act
      configureHiding(const {});

      // Assert
      expect(DebugTimelineRecorder.instance.isStarted, isTrue);
      expect(DebugPerformanceMetrics.instance.isStarted, isTrue);
      expect(DebugKitRuntime.recordsCrashes(DevScope.config), isTrue);
    });

    test('should not follow taps with the timeline hidden', () {
      // Arrange

      // Act
      configureHiding(const {'timeline'});
      DebugTimeline.instance.record(DebugTimelineEventKind.lifecycle, 'step');

      // Assert
      expect(DebugTimelineRecorder.instance.isStarted, isFalse);
      expect(DebugTimeline.instance.events, isEmpty);
    });

    test('should not follow frame timings with performance hidden', () {
      // Arrange

      // Act
      configureHiding(const {'performance'});

      // Assert
      expect(DebugPerformanceMetrics.instance.isStarted, isFalse);
    });

    // Under `flutter test` configure never installs the crash handlers:
    // this starts the crashes as outside tests, with a reporter of its own.
    Future<DebugCrashReporter> startCrashesOutsideTests() async {
      final directory = Directory.systemTemp.createTempSync('devscope');
      addTearDown(() => directory.deleteSync(recursive: true));
      final reporter = DebugCrashReporter();
      addTearDown(reporter.uninstall);
      await startDebugCrashes(
        DevScope.config,
        reporter: reporter,
        store: DebugCrashStore(
          file: DebugTextFile(
            DebugCrashStore.fileName,
            directoryPath: () async => directory.path,
          ),
        ),
        isRunningTests: false,
      );
      return reporter;
    }

    test('should not install crash handlers with crashes hidden', () async {
      // Arrange
      configureHiding(const {'crashes'});

      // Act
      final reporter = await startCrashesOutsideTests();

      // Assert
      expect(DebugKitRuntime.recordsCrashes(DevScope.config), isFalse);
      expect(reporter.isInstalled, isFalse);
    });

    test('should install crash handlers with crashes shown', () async {
      // Arrange
      configureHiding(const {});

      // Act
      final reporter = await startCrashesOutsideTests();

      // Assert
      expect(DebugKitRuntime.recordsCrashes(DevScope.config), isTrue);
      expect(reporter.isInstalled, isTrue);
    });

    test('should not capture calls with the inspector hidden', () async {
      // Arrange
      configureHiding(const {'network-inspector'});
      final dio = dioWithKit();

      // Act
      await dio.get<Object?>('/v1/profile');

      // Assert
      expect(DebugNetworkLog.instance.calls, isEmpty);
    });

    test('should not inject faults with network chaos hidden', () async {
      // Arrange
      configureHiding(const {'network-chaos'});
      DebugNetworkChaos.instance.setGlobalFault(DebugNetworkFault.offline);
      final dio = dioWithKit();

      // Act
      final response = await dio.get<Object?>('/v1/profile');

      // Assert
      expect(response.statusCode, 200);
      // Capture, chaos and mocks: a hidden tool keeps its interceptor.
      expect(DevScope.dioInterceptors(), hasLength(3));
    });
  });
}

class _OkHttpClientAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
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
