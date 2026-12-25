import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/environment/debug_environment_module.dart';
import 'package:devscope/src/environment/debug_environment_screen.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/screens/debug_network_resend_screen.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  const environments = [
    DebugKitEnvironmentInfo(name: 'dev', baseUrl: 'https://dev.example.com'),
    DebugKitEnvironmentInfo(
      name: 'staging',
      baseUrl: 'https://staging.example.com',
    ),
    DebugKitEnvironmentInfo(
      name: 'live',
      baseUrl: 'https://api.example.com',
      isProduction: true,
    ),
    DebugKitEnvironmentInfo(name: 'eu', baseUrl: 'https://eu.pay.example.com'),
  ];
  late DebugAppRestart restart;
  late Talker talker;
  late String usedName;
  late int restartCount;
  late int closeCount;

  void configure({
    FutureOr<void> Function(DebugKitEnvironmentInfo)? switchEnvironment,
  }) => DevScope.configure(
    DevScopeConfig(
      talker: talker,
      opensOnShake: false,
      environment: () =>
          environments.firstWhere((each) => each.name == usedName),
      environments: environments,
      switchEnvironment:
          switchEnvironment ?? (environment) => usedName = environment.name,
      qaAccess: DevScopeQaAccess.callback(
        (context) async => true,
        productionHosts: const {'pay.example.com'},
      ),
    ),
  );

  setUp(() {
    restart = DebugAppRestart();
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    usedName = 'dev';
    restartCount = 0;
    closeCount = 0;
    configure();
  });
  tearDown(() {
    restart.dispose();
    DebugQaBuild.resetOverrides();
    DevScope.reset();
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        home: DebugEnvironmentScreen(
          restart: restart,
          closeApp: () => closeCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> switchTo(
    WidgetTester tester,
    String name, {
    String button = 'Switch',
  }) async {
    await tester.tap(find.text('Switch to $name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  group('the Environment tool', () {
    testWidgets('should mark the server in use', (tester) async {
      // Arrange

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.text('In use'), findsOneWidget);
      expect(find.text('Switch to dev'), findsNothing);
      expect(find.text('Switch to staging'), findsOneWidget);
    });

    testWidgets('should switch, then restart the app', (tester) async {
      // Arrange
      restart.addListener(() => restartCount++);
      await pumpScreen(tester);

      // Act
      await switchTo(tester, 'staging');

      // Assert
      expect(usedName, 'staging');
      expect(restartCount, 1);
    });

    testWidgets('should change nothing when the tester cancels', (
      tester,
    ) async {
      // Arrange
      restart.addListener(() => restartCount++);
      await pumpScreen(tester);

      // Act
      await switchTo(tester, 'staging', button: 'Cancel');

      // Assert
      expect(usedName, 'dev');
      expect(restartCount, 0);
    });

    testWidgets('should offer to close an app it cannot restart', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await switchTo(tester, 'staging');
      await tester.tap(find.text('Close the app'));
      await tester.pumpAndSettle();

      // Assert
      expect(closeCount, 1);
      expect(find.text('Switch to staging'), findsNothing);
    });

    testWidgets('should not restart when the app could not switch', (
      tester,
    ) async {
      // Arrange
      configure(switchEnvironment: (_) => throw StateError('no storage'));
      restart.addListener(() => restartCount++);
      await pumpScreen(tester);

      // Act
      await switchTo(tester, 'staging');

      // Assert
      expect(restartCount, 0);
      expect(find.text('Switch to staging'), findsOneWidget);
      expect(
        talker.history.map((line) => line.generateTextMessage()).join('\n'),
        contains('could not switch to staging'),
      );
    });

    testWidgets('should say it cannot tell when the app does not answer', (
      tester,
    ) async {
      // Arrange
      configure(switchEnvironment: (_) => Completer<void>().future);
      restart.addListener(() => restartCount++);
      await pumpScreen(tester);
      await tester.tap(find.text('Switch to staging'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch'));

      // Act
      await tester.pump();
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('may have switched or not'), findsOneWidget);
      expect(find.text('Restart the app'), findsOneWidget);
      expect(restartCount, 0);
    });

    testWidgets('should warn before production in a debug build', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.text('Switch to live'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('This is production'), findsOneWidget);
    });

    testWidgets('should warn before a production host too', (tester) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.text('Switch to eu'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('This is production'), findsOneWidget);
    });

    testWidgets('should not resend a call of production after switching', (
      tester,
    ) async {
      // Arrange
      final call = DebugNetworkCall(
        id: 1,
        method: 'GET',
        url: 'https://api.example.com/v1/cards',
        requestHeaders: const {},
        requestBody: null,
        startedAt: DateTime(2026),
      );

      // Act
      await tester.pumpWidget(
        TestApp(home: DebugNetworkResendScreen(call: call)),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.textContaining('This URL is production'), findsOneWidget);
    });

    testWidgets('should never offer production in a QA build', (tester) async {
      // Arrange
      DebugQaBuild.isQaBuildOverride = true;
      DebugQaBuild.expiresOverride = '2027-01-20';
      DebugQaBuild.clockOverride = () => DateTime(2027, 1, 10);

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.text('Switch to live'), findsNothing);
      expect(find.text('Switch to eu'), findsNothing);
      expect(find.text('Production: not in a QA build.'), findsNWidgets(2));
      expect(find.text('Switch to staging'), findsOneWidget);
    });
  });

  group('DebugEnvironmentModule', () {
    test('should show only when the app gave its servers', () {
      // Arrange
      const module = DebugEnvironmentModule();
      final isShownWith = module.isAvailable;

      // Act
      DevScope.configure(DevScopeConfig(talker: talker, opensOnShake: false));

      // Assert
      expect(isShownWith, isTrue);
      expect(module.isAvailable, isFalse);
    });

    test('should refuse servers without a way to switch', () {
      // Arrange

      // Act
      DevScopeConfig build() =>
          DevScopeConfig(talker: talker, environments: environments);

      // Assert
      expect(build, throwsAssertionError);
    });
  });
}
