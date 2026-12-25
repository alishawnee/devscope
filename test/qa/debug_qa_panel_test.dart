import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/screens/debug_network_resend_screen.dart';
import 'package:devscope/src/panel/debug_bug_button.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:devscope/src/panel/shake/debug_shake_opener.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/qa/debug_qa_lock.dart';
import 'package:devscope/src/qa/debug_qa_screens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

// DebugKit.isEnabled is a compile-time constant, on in tests: these run
// unless `flutter test --dart-define=DEBUG_KIT=false`.
void main() =>
    group('QA builds in the panel', _tests, skip: !DebugKit.isEnabled);

void _tests() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late Talker appTalker;

  const pin = '483920';
  final pinAccess = DevScopeQaAccess.pin(
    DevScopeQaAccess.sha256Hex(pin),
    productionHosts: const {'api.example.com'},
  );

  setUp(() {
    now = DateTime(2027, 1, 10, 12);
    appTalker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DebugQaBuild.clockOverride = () => now;
    DebugQaBuild.isQaBuildOverride = true;
    DebugQaBuild.expiresOverride = '2027-01-20';
  });

  tearDown(() {
    DebugQaBuild.resetOverrides();
    DevScope.reset();
  });

  void configureKit({
    DevScopeQaAccess? qaAccess,
    bool isProduction = false,
    String baseUrl = 'https://uat.example.com/v1',
    bool opensOnShake = false,
  }) {
    DevScope.configure(
      DevScopeConfig(
        talker: appTalker,
        opensOnShake: opensOnShake,
        capturesScreenshots: false,
        qaAccess: qaAccess,
        environment: () => DebugKitEnvironmentInfo(
          name: isProduction ? 'prod' : 'uat',
          baseUrl: baseUrl,
          isProduction: isProduction,
        ),
      ),
    );
  }

  Future<GlobalKey<NavigatorState>> pumpApp(WidgetTester tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('app screen')),
      ),
    );
    return navigatorKey;
  }

  Future<void> openPanel(
    WidgetTester tester,
    GlobalKey<NavigatorState> navigatorKey,
  ) async {
    unawaited(DebugPanelOpener.open(navigatorKey.currentState!));
    await tester.pumpAndSettle();
  }

  Future<void> enterPin(WidgetTester tester, String value) async {
    await tester.enterText(find.byKey(DebugQaPinScreen.fieldKey), value);
    await tester.tap(find.byKey(DebugQaPinScreen.unlockKey));
    await tester.pumpAndSettle();
  }

  bool hasWarning(String text) => appTalker.history.any(
    (log) =>
        log.logLevel == LogLevel.warning && (log.message ?? '').contains(text),
  );

  group('a QA build stays inert without what it needs', () {
    testWidgets('should not open without an access gate', (tester) async {
      // Arrange
      configureKit();
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(find.byType(DebugQaPinScreen), findsNothing);
      expect(hasWarning('needs DevScopeConfig.qaAccess'), isTrue);
      expect(DevScope.talker.settings.enabled, isFalse);
    });

    testWidgets('should warn once only', (tester) async {
      // Arrange
      configureKit();
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);
      await openPanel(tester, navigatorKey);

      // Assert
      final warnings = appTalker.history.where(
        (log) => log.logLevel == LogLevel.warning,
      );
      expect(warnings, hasLength(1));
    });

    for (final (raw, reason) in [
      ('', 'no expiry date'),
      ('2027-01-09', 'expired on 2027-01-09'),
      ('next week', 'is not a YYYY-MM-DD date'),
    ]) {
      testWidgets('should not open with the expiry "$raw"', (tester) async {
        // Arrange
        DebugQaBuild.expiresOverride = raw;
        configureKit(qaAccess: pinAccess);
        final navigatorKey = await pumpApp(tester);

        // Act
        await openPanel(tester, navigatorKey);

        // Assert
        expect(find.byType(DebugHomeScreen), findsNothing);
        expect(find.byType(DebugQaPinScreen), findsNothing);
        expect(hasWarning(reason), isTrue);
      });
    }

    testWidgets('should not open with a PIN hash that is not valid', (
      tester,
    ) async {
      // Arrange
      configureKit(qaAccess: const DevScopeQaAccess.pin(pin));
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(hasWarning('not 64 hex digits'), isTrue);
    });
  });

  group('the PIN gate', () {
    testWidgets('should ask for the PIN, then open the home', (tester) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);
      final isAskedFirst = find.byType(DebugQaPinScreen).evaluate().isNotEmpty;
      await enterPin(tester, pin);

      // Assert
      expect(isAskedFirst, isTrue);
      expect(find.byType(DebugQaPinScreen), findsNothing);
      expect(find.byType(DebugHomeScreen), findsOneWidget);
      expect(find.byKey(DebugQaBuildBanner.bannerKey), findsOneWidget);
      expect(find.text('QA BUILD · expires 2027-01-20'), findsOneWidget);
    });

    testWidgets('should refuse a wrong PIN, then make the tester wait', (
      tester,
    ) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);
      await openPanel(tester, navigatorKey);

      // Act
      await enterPin(tester, '000000');
      final firstError = find.text('Wrong PIN').evaluate().isNotEmpty;
      await enterPin(tester, '000001');
      await enterPin(tester, '000002');
      await enterPin(tester, pin);

      // Assert
      expect(firstError, isTrue);
      expect(find.textContaining('try again in 30 s'), findsOneWidget);
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(DebugQaLock.isUnlocked, isFalse);
    });

    testWidgets('should not fail when the wait ends as the PIN is sent', (
      tester,
    ) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);
      await openPanel(tester, navigatorKey);
      for (final wrongPin in ['000000', '000001', '000002']) {
        await enterPin(tester, wrongPin);
      }
      // The wait is over right after the lock refused the PIN.
      DebugQaBuild.clockOverride = () =>
          '${StackTrace.current}'.contains('tryPin')
          ? now
          : now.add(DebugQaLock.firstWait);

      // Act
      await enterPin(tester, pin);

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.byType(DebugQaPinScreen), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('should not ask again while unlocked', (tester) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);
      await openPanel(tester, navigatorKey);
      await enterPin(tester, pin);
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      // Act
      now = now.add(const Duration(minutes: 1));
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugQaPinScreen), findsNothing);
      expect(find.byType(DebugHomeScreen), findsOneWidget);
    });

    testWidgets('should ask again after lockAfter idle', (tester) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);
      await openPanel(tester, navigatorKey);
      await enterPin(tester, pin);
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      // Act
      now = now.add(const Duration(minutes: 6));
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugQaPinScreen), findsOneWidget);
      expect(find.byType(DebugHomeScreen), findsNothing);
    });

    testWidgets('should close the panel after lockAfter in the background', (
      tester,
    ) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();
      await openPanel(tester, navigatorKey);
      await enterPin(tester, pin);

      // Act
      DebugQaLock.didGoToBackground();
      now = now.add(const Duration(minutes: 6));
      DebugQaLock.didComeBack();
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(find.text('app screen'), findsOneWidget);
      expect(DebugQaLock.isUnlocked, isFalse);
    });

    testWidgets('should show the locked page for a home pushed directly', (
      tester,
    ) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);

      // Act
      unawaited(
        navigatorKey.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const DebugHomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugQaRefusalScreen), findsOneWidget);
      expect(find.textContaining('it is locked'), findsOneWidget);
    });
  });

  group('the callback gate', () {
    final answers = <(String, Future<bool> Function(), bool)>[
      ('yes', () async => true, true),
      ('no', () async => false, false),
      ('an error', () async => throw StateError('no biometrics'), false),
    ];
    for (final (name, answer, opens) in answers) {
      testWidgets('should ${opens ? '' : 'not '}open when it answers $name', (
        tester,
      ) async {
        // Arrange
        configureKit(
          qaAccess: DevScopeQaAccess.callback((context) => answer()),
        );
        final navigatorKey = await pumpApp(tester);

        // Act
        await openPanel(tester, navigatorKey);

        // Assert
        expect(
          find.byType(DebugHomeScreen),
          opens ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  group('a QA build refuses production', () {
    testWidgets('should refuse when the environment is production', (
      tester,
    ) async {
      // Arrange
      configureKit(qaAccess: pinAccess, isProduction: true);
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugQaRefusalScreen), findsOneWidget);
      expect(find.textContaining('talks to production'), findsOneWidget);
      expect(find.byType(DebugQaPinScreen), findsNothing);
      expect(find.byType(DebugHomeScreen), findsNothing);
    });

    testWidgets('should refuse when the environment cannot be read', (
      tester,
    ) async {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: appTalker,
          capturesScreenshots: false,
          qaAccess: pinAccess,
          environment: () => throw StateError('not ready'),
        ),
      );
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugQaRefusalScreen), findsOneWidget);
      expect(find.textContaining('could not say which'), findsOneWidget);
      expect(find.byType(DebugHomeScreen), findsNothing);
    });

    testWidgets('should refuse a production host or its subdomain', (
      tester,
    ) async {
      // Arrange
      configureKit(
        qaAccess: pinAccess,
        baseUrl: 'https://eu.API.example.com/v1',
      );
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugQaRefusalScreen), findsOneWidget);
      expect(find.textContaining('a production host'), findsOneWidget);
    });

    testWidgets('should not refuse a host that only ends the same way', (
      tester,
    ) async {
      // Arrange
      configureKit(
        qaAccess: pinAccess,
        baseUrl: 'https://notapi.example.com/v1',
      );
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugQaRefusalScreen), findsNothing);
      expect(find.byType(DebugQaPinScreen), findsOneWidget);
    });
  });

  group('a QA build has safer defaults', () {
    testWidgets('should show the QA badge on the bug button', (tester) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);

      // Act
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugBugButton), findsOneWidget);
      expect(find.byKey(DebugBugButton.qaBadgeKey), findsOneWidget);
    });

    testWidgets('should not show the badge outside a QA build', (tester) async {
      // Arrange
      DebugQaBuild.isQaBuildOverride = null;
      configureKit();
      final navigatorKey = await pumpApp(tester);

      // Act
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugBugButton), findsOneWidget);
      expect(find.byKey(DebugBugButton.qaBadgeKey), findsNothing);
    });

    testWidgets('should hide the bug button once the build expired', (
      tester,
    ) async {
      // Arrange
      configureKit(qaAccess: pinAccess);
      final navigatorKey = await pumpApp(tester);
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();

      // Act
      now = DateTime(2027, 1, 21);
      DebugPanelOpener.isUnlocking.value = true;
      DebugPanelOpener.isUnlocking.value = false;
      await tester.pumpAndSettle();

      // Assert
      expect(find.byKey(DebugBugButton.qaBadgeKey), findsNothing);
    });

    test('should not open on a shake unless the access allows it', () {
      // Arrange

      // Act
      configureKit(qaAccess: pinAccess, opensOnShake: true);

      // Assert
      expect(DebugShakeOpener.isListening, isFalse);
    });

    testWidgets('should turn Edit and resend off', (tester) async {
      // Arrange
      final call = DebugNetworkCall(
        id: 1,
        method: 'GET',
        url: 'https://uat.example.com/v1/profile',
        requestHeaders: const {},
        startedAt: DateTime(2027, 1, 10),
        statusCode: 200,
        requestBody: null,
      );

      // Act
      await tester.pumpWidget(
        TestApp(
          home: DebugNetworkResendScreen(call: call, isProduction: false),
        ),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(
        find.text('Resending is turned off in QA builds.'),
        findsOneWidget,
      );
      final sendButton = tester.widget<DkButton>(find.byType(DkButton));
      expect(sendButton.onPressed, isNull);
    });

    test('should refuse to read mocks over http', () async {
      // Arrange
      final source = DevMockSource.url('http://192.168.1.20:8080/__dev/mocks');

      // Act
      final read = source.read();

      // Assert
      await expectLater(read, throwsA(isA<StateError>()));
    });
  });

  group('a debug build with an access gate', () {
    testWidgets('should ask for the PIN too', (tester) async {
      // Arrange
      DebugQaBuild.isQaBuildOverride = null;
      configureKit(qaAccess: pinAccess, isProduction: true);
      final navigatorKey = await pumpApp(tester);

      // Act
      await openPanel(tester, navigatorKey);

      // Assert
      expect(find.byType(DebugQaRefusalScreen), findsNothing);
      expect(find.byType(DebugQaPinScreen), findsOneWidget);
    });
  });
}
