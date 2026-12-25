import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/current_user/debug_current_user_module.dart';
import 'package:devscope/src/current_user/debug_current_user_screen.dart';
import 'package:devscope/src/device/debug_device_identity.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../utils/test_app.dart';

void main() {
  late Talker talker;
  late List<String> copiedTexts;

  setUp(() {
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    copiedTexts = [];
    PackageInfo.setMockInitialValues(
      appName: 'Shop App',
      packageName: 'com.example.shop',
      version: '1.4.0',
      buildNumber: '312',
      buildSignature: '',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedTexts.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    DevScope.reset();
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    FutureOr<Map<String, Object?>?> Function() currentUser, {
    Future<DebugDeviceIdentity> Function()? readDevice,
  }) async {
    DevScope.configure(
      DevScopeConfig(
        talker: talker,
        opensOnShake: false,
        environment: () => const DebugKitEnvironmentInfo(name: 'staging'),
        currentUser: currentUser,
      ),
    );
    await tester.pumpWidget(
      TestApp(
        home: DebugCurrentUserScreen(
          identityReader: DebugDeviceIdentityReader(
            read:
                readDevice ??
                () async => const DebugDeviceIdentity(
                  model: 'iPhone 15 Pro',
                  vendorId: '3F2504E0-4F89',
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('should show the tool only when the app gives its user', () {
    // Arrange
    const module = DebugCurrentUserModule();
    final isAvailableBefore = module.isAvailable;

    // Act
    DevScope.configure(
      DevScopeConfig(
        talker: talker,
        opensOnShake: false,
        currentUser: () => null,
      ),
    );

    // Assert
    expect(isAvailableBefore, isFalse);
    expect(module.isAvailable, isTrue);
  });

  testWidgets('should copy the user masked, with the app and environment', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester, () async => {'userId': 48213, 'token': 'abc123'});

    // Act
    await tester.tap(find.text('Copy for a ticket'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.textContaining('48213'), findsOneWidget);
    expect(find.textContaining('abc123'), findsNothing);
    final lines = copiedTexts.single.split('\n');
    expect(lines, contains('userId: 48213'));
    expect(lines, contains('token: (redacted)'));
    expect(lines, contains('App: Shop App 1.4.0 (312)'));
    expect(lines, contains('Environment: staging'));
    expect(lines, contains('Model: iPhone 15 Pro'));
    expect(lines, contains('Device ID: 3F2504E0-4F89'));
  });

  testWidgets('should say so when no one is signed in', (tester) async {
    // Act
    await pumpScreen(tester, () => null);

    // Assert
    expect(find.text('Not signed in.'), findsOneWidget);
    await tester.tap(find.text('Copy for a ticket'));
    await tester.pumpAndSettle();
    final lines = copiedTexts.single.split('\n');
    expect(lines, contains('User: not signed in'));
    expect(lines, contains('Model: iPhone 15 Pro'));
  });

  testWidgets('should wait for the device before it copies', (tester) async {
    // Arrange
    final device = Completer<DebugDeviceIdentity>();
    await pumpScreen(
      tester,
      () => {'address': 'Karrada\nBaghdad'},
      readDevice: () => device.future,
    );

    // Act
    await tester.tap(find.text('Copy for a ticket'));
    await tester.pump();
    final copiedBefore = copiedTexts.length;
    device.complete(const DebugDeviceIdentity(model: 'iPhone 15 Pro'));
    await tester.pumpAndSettle();

    // Assert
    expect(copiedBefore, 0);
    final lines = copiedTexts.single.split('\n');
    expect(lines, contains('Model: iPhone 15 Pro'));
    expect(lines, contains('address: Karrada Baghdad'));
  });

  testWidgets('should stop waiting for an app that does not answer', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester, () => Completer<Map<String, Object?>?>().future);
    final isReading = find.text('Reading…').evaluate().isNotEmpty;

    // Act
    await tester.pump(DebugCurrentUserScreen.readTimeout);
    await tester.pumpAndSettle();
    final hasFailed = find
        .textContaining('could not give its user')
        .evaluate()
        .isNotEmpty;
    await tester.tap(find.byTooltip('Reload'));
    await tester.pump();
    final isReadingAgain = find.text('Reading…').evaluate().isNotEmpty;
    await tester.pump(DebugCurrentUserScreen.readTimeout);

    // Assert
    expect(isReading, isTrue);
    expect(hasFailed, isTrue);
    expect(isReadingAgain, isTrue);
  });

  testWidgets('should say so when the app fails to give its user', (
    tester,
  ) async {
    // Act
    await pumpScreen(tester, () => throw StateError('no session yet'));

    // Assert
    expect(tester.takeException(), isNull);
    expect(find.textContaining('could not give its user'), findsOneWidget);
    expect(talker.history, hasLength(1));
  });

  testWidgets('should read the user again when reloaded', (tester) async {
    // Arrange
    Map<String, Object?>? user;
    await pumpScreen(tester, () => user);
    user = {'userId': 7};

    // Act
    await tester.tap(find.byTooltip('Reload'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.text('Not signed in.'), findsNothing);
    expect(find.textContaining('userId'), findsOneWidget);
  });
}
