import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/fresh_start/debug_fresh_start.dart';
import 'package:devscope/src/fresh_start/debug_fresh_start_module.dart';
import 'package:devscope/src/fresh_start/debug_fresh_start_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  late DebugAppRestart restart;
  late int closeCount;

  void configure({
    ThemeMode Function()? readThemeMode,
    void Function(ThemeMode)? writeThemeMode,
    FutureOr<void> Function()? clearAppData,
  }) => DevScope.configure(
    DevScopeConfig(
      talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
      opensOnShake: false,
      readThemeMode: readThemeMode,
      writeThemeMode: writeThemeMode,
      clearAppData: clearAppData,
    ),
  );

  setUp(() {
    restart = DebugAppRestart();
    closeCount = 0;
    configure();
  });
  tearDown(() {
    restart.dispose();
    DevScope.reset();
  });

  Future<void> pumpScreen(
    WidgetTester tester,
    FutureOr<void> Function() clearAppData, {
    List<DebugStorage> storages = const [],
  }) async {
    tester.view
      ..physicalSize = const Size(800, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(
        home: DebugFreshStartScreen(
          freshStart: DebugFreshStart(
            storages: storages,
            clearAppData: clearAppData,
          ),
          restart: restart,
          closeApp: () => closeCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> erase(WidgetTester tester, {String button = 'Erase'}) async {
    await tester.tap(find.text('Erase and start fresh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(button));
    await tester.pumpAndSettle();
  }

  group('the Start fresh tool', () {
    testWidgets('should erase nothing when the tester cancels', (tester) async {
      // Arrange
      var eraseCount = 0;
      await pumpScreen(tester, () => eraseCount++);

      // Act
      await erase(tester, button: 'Cancel');

      // Assert
      expect(eraseCount, 0);
      expect(find.text('Erase and start fresh'), findsOneWidget);
    });

    testWidgets('should restart the app in place when it can', (tester) async {
      // Arrange
      var eraseCount = 0;
      var restartCount = 0;
      restart.addListener(() => restartCount++);
      await pumpScreen(tester, () => eraseCount++);

      // Act
      await erase(tester);

      // Assert
      expect(eraseCount, 1);
      expect(restartCount, 1);
      expect(find.text('Close the app'), findsNothing);
    });

    testWidgets('should offer to close an app it cannot restart', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester, () {});

      // Act
      await erase(tester);
      await tester.tap(find.text('Close the app'));
      await tester.pumpAndSettle();

      // Assert
      expect(closeCount, 1);
      expect(find.text('Erase and start fresh'), findsNothing);
    });

    testWidgets('should name what failed and not restart by itself', (
      tester,
    ) async {
      // Arrange
      var isBroken = true;
      var restartCount = 0;
      restart.addListener(() => restartCount++);
      await pumpScreen(tester, () {
        if (isBroken) throw StateError('no database');
      });

      // Act
      await erase(tester);
      final restartsAfterFailure = restartCount;
      isBroken = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Erase'));
      await tester.pumpAndSettle();

      // Assert
      expect(restartsAfterFailure, 0);
      expect(restartCount, 1);
    });

    testWidgets('should say that the chosen server may be erased', (
      tester,
    ) async {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          opensOnShake: false,
          environments: const [DebugKitEnvironmentInfo(name: 'dev')],
          switchEnvironment: (_) {},
        ),
      );

      // Act
      await pumpScreen(tester, () {});

      // Assert
      expect(find.textContaining('chosen in Environment'), findsOneWidget);
    });

    testWidgets('should say which storages are kept', (tester) async {
      // Arrange

      // Act
      await pumpScreen(
        tester,
        () {},
        storages: [DebugStorage(name: 'Audit', read: () => {})],
      );

      // Assert
      expect(find.text('Kept: read-only'), findsOneWidget);
      expect(find.text('Audit'), findsOneWidget);
    });

    testWidgets('should restart even when the panel closes meanwhile', (
      tester,
    ) async {
      // Arrange
      final cleanup = Completer<void>();
      var restartCount = 0;
      restart.addListener(() => restartCount++);
      await pumpScreen(tester, () => cleanup.future);
      await tester.tap(find.text('Erase and start fresh'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Erase'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Act
      await tester.pumpWidget(const SizedBox());
      cleanup.complete();
      await tester.pumpAndSettle();

      // Assert
      expect(tester.takeException(), isNull);
      expect(restartCount, 1);
    });

    testWidgets("should give the app its theme back when it isn't erased", (
      tester,
    ) async {
      // Arrange
      var savedTheme = ThemeMode.light;
      configure(
        readThemeMode: () => savedTheme,
        writeThemeMode: (mode) => savedTheme = mode,
      );
      await pumpScreen(tester, () => throw StateError('no database'));
      final themeInPanel = savedTheme;

      // Act
      await erase(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      // Assert
      expect(themeInPanel, ThemeMode.dark);
      expect(savedTheme, ThemeMode.light);
    });

    testWidgets('should not save the old theme again after erasing it', (
      tester,
    ) async {
      // Arrange
      var savedTheme = ThemeMode.light;
      configure(
        readThemeMode: () => savedTheme,
        writeThemeMode: (mode) => savedTheme = mode,
      );
      await pumpScreen(tester, () => savedTheme = ThemeMode.system);

      // Act
      await erase(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      // Assert
      expect(savedTheme, ThemeMode.system);
    });
  });

  group('DebugFreshStartModule', () {
    test('should show only when the app can be erased', () {
      // Arrange
      const module = DebugFreshStartModule();
      final isShownWithout = module.isAvailable;

      // Act
      configure(clearAppData: () {});

      // Assert
      expect(isShownWithout, isFalse);
      expect(module.isAvailable, isTrue);
    });
  });
}
