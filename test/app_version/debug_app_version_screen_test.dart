import 'package:devscope/devscope.dart';
import 'package:devscope/src/app_version/debug_app_version_module.dart';
import 'package:devscope/src/app_version/debug_app_version_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  late DebugAppVersion appVersion;
  late DebugAppRestart restart;

  setUp(() {
    appVersion = DebugAppVersion();
    restart = DebugAppRestart();
  });
  tearDown(DevScope.reset);

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        home: DebugAppVersionScreen(appVersion: appVersion, restart: restart),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('should show the tool only to an app that reads it', () {
    // Arrange
    const module = DebugAppVersionModule();
    final isAvailableBefore = module.isAvailable;

    // Act
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        usesDebugAppVersion: true,
      ),
    );

    // Assert
    expect(isAvailableBefore, isFalse);
    expect(module.isAvailable, isTrue);
  });

  test('should mark its tile in a word, however long the version', () {
    // Arrange
    const module = DebugAppVersionModule();
    final labelBefore = module.statusLabel;

    // Act
    DebugAppVersion.instance.pretend('10.12.3-staging+1234');

    // Assert
    expect(labelBefore, isNull);
    expect(module.statusLabel, 'Changed');
  });

  testWidgets('should use an old version, then the installed one again', (
    tester,
  ) async {
    // Arrange
    appVersion.read('3.2.1');
    await pumpScreen(tester);

    // Act
    await tester.tap(find.text('Very old (0.0.1)'));
    await tester.pumpAndSettle();
    final pretended = appVersion.pretended;
    final isInstalledShown = find
        .text('installed: 3.2.1')
        .evaluate()
        .isNotEmpty;
    await tester.tap(find.byTooltip('Back to the installed version'));
    await tester.pumpAndSettle();

    // Assert
    expect(pretended, '0.0.1');
    expect(isInstalledShown, isTrue);
    expect(appVersion.pretended, isNull);
    expect(find.text('the installed version'), findsOneWidget);
  });

  testWidgets('should use a typed version, and refuse another text', (
    tester,
  ) async {
    // Arrange
    await pumpScreen(tester);

    // Act
    await tester.enterText(find.byType(TextField), 'latest');
    await tester.tap(find.text('Use this version'));
    await tester.pumpAndSettle();
    final isRefused =
        appVersion.pretended == null &&
        find.textContaining('Enter a version').evaluate().isNotEmpty;
    await tester.enterText(find.byType(TextField), '2.0.0');
    await tester.tap(find.text('Use this version'));
    await tester.pumpAndSettle();

    // Assert
    expect(isRefused, isTrue);
    expect(appVersion.pretended, '2.0.0');
    expect(find.textContaining('Enter a version'), findsNothing);
  });

  testWidgets('should say so when the app never read its version', (
    tester,
  ) async {
    // Act
    await pumpScreen(tester);

    // Assert
    expect(find.text('Not known yet'), findsOneWidget);
    expect(find.textContaining('DebugAppVersion.of()'), findsOneWidget);
  });

  testWidgets('should start the app again only where it can', (tester) async {
    // Arrange
    await pumpScreen(tester);
    final isOfferedBefore = find.text('Restart the app').evaluate().isNotEmpty;
    final isWarnedBefore = find
        .textContaining('DebugAppRestartScope')
        .evaluate()
        .isNotEmpty;
    var restarts = 0;
    restart.addListener(() => restarts++);
    await tester.pumpWidget(const SizedBox());
    await pumpScreen(tester);
    final isWarned = find
        .textContaining('DebugAppRestartScope')
        .evaluate()
        .isNotEmpty;

    // Act
    await tester.tap(find.text('Restart the app'));
    await tester.pumpAndSettle();

    // Assert
    expect(isOfferedBefore, isFalse);
    expect(isWarnedBefore, isTrue);
    expect(isWarned, isFalse);
    expect(restarts, 1);
  });
}
