import 'package:devscope/devscope.dart';
import 'package:devscope/src/bug_report/debug_bug_report_builder.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DebugStateLog stateLog;
  late DebugTimeline timeline;
  late Talker talker;

  setUp(() {
    stateLog = DebugStateLog();
    timeline = DebugTimeline();
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  });

  DebugBugReportBuilder builder({DevScopeConfig? config}) =>
      DebugBugReportBuilder(
        talker: talker,
        config: config ?? DevScopeConfig(talker: talker),
        networkLog: DebugNetworkLog(),
        chaos: DebugNetworkChaos(),
        uiOverrides: DebugUiOverrides(repaintEverything: () {}),
        crashStore: DebugCrashStore(),
        timeline: timeline,
        stateLog: stateLog,
        featureFlags: DebugFeatureFlags(),
        clock: () => DateTime(2026, 12, 10),
      );

  group('the bug report builder gathers what the kit recorded', () {
    test('should carry the logs and the timeline of the given sources', () {
      // Arrange
      talker.info('Checkout opened');
      timeline.record(DebugTimelineEventKind.screen, 'Open /checkout');

      // Act
      final report = builder().build(
        description: 'Pay does nothing',
        routeLocation: '/checkout',
        deviceRows: const {'OS': 'android'},
      );

      // Assert
      expect(report.createdAt, DateTime(2026, 12, 10));
      expect(report.logLines.single, contains('Checkout opened'));
      expect(report.timelineLines.single, contains('Open /checkout'));
      expect(report.deviceRows, {'OS': 'android'});
    });

    test('should build the report when the app callbacks throw', () {
      // Arrange
      final config = DevScopeConfig(
        talker: talker,
        environment: () => throw StateError('not ready'),
        activeStateRows: () => throw StateError('not ready'),
      );

      // Act
      final report = builder(config: config).build(
        description: 'Pay does nothing',
        routeLocation: '/checkout',
        deviceRows: const {},
      );

      // Assert
      expect(report.debugStateRows['App state'], contains('could not give it'));
      expect(talker.history, hasLength(2));
    });

    test('should name each piece of state without its value', () {
      // Arrange
      stateLog.recordValue(
        Object(),
        label: 'ProfileBloc',
        value: 'name: Ali Hassan',
      );

      // Act
      final report = builder().build(
        description: '',
        routeLocation: '/profile',
        deviceRows: const {},
      );

      // Assert
      expect(report.providerStateLines.single, startsWith('ProfileBloc: Data'));
      expect(report.providerStateLines.single, isNot(contains('Ali')));
    });

    for (final isHidden in [false, true]) {
      test('should ${isHidden ? 'not ' : ''}say that the clock was moved with '
          'its tool ${isHidden ? 'hidden' : 'shown'}', () {
        // Arrange
        DevScope.configure(
          DevScopeConfig(
            talker: talker,
            opensOnShake: false,
            usesDebugClock: true,
            hiddenModuleIds: {if (isHidden) 'clock'},
          ),
        );
        addTearDown(DevScope.reset);
        DebugClock.instance.moveBy(const Duration(days: 1));

        // Act
        final report = builder().build(
          description: '',
          routeLocation: '/',
          deviceRows: const {},
        );

        // Assert
        expect(
          report.debugStateRows['App clock'],
          isHidden ? isNull : '1 d ahead',
        );
      });
    }

    test('should name the environment without package info', () {
      // Arrange
      final config = DevScopeConfig(
        talker: talker,
        environment: () => const DebugKitEnvironmentInfo(name: 'staging'),
      );

      // Act
      final report = builder(
        config: config,
      ).build(description: '', routeLocation: '/', deviceRows: const {});

      // Assert
      expect(report.appRows['Environment'], 'staging');
      expect(report.appRows['Version'], contains('could not be read'));
      expect(report.appRows, isNot(contains('App')));
    });
  });
}
