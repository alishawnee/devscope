import 'package:devscope/src/restart/debug_app_restart.dart';
import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ThemeMode appMode;
  late List<ThemeMode> writes;

  void useAppThemeMode(ThemeMode mode) {
    appMode = mode;
    writes = [];
    DebugDarkModeLock.useThemeMode(
      read: () => appMode,
      write: (mode) {
        writes.add(mode);
        appMode = mode;
      },
    );
  }

  tearDown(DebugDarkModeLock.reset);

  // Runs a frame, and with it the lock's post-frame writes.
  Future<void> nextFrame(WidgetTester tester) async {
    tester.binding.scheduleFrame();
    await tester.pump();
  }

  testWidgets('should give the theme back before the app restarts', (
    tester,
  ) async {
    // Arrange
    useAppThemeMode(ThemeMode.light);
    final restart = DebugAppRestart();
    addTearDown(restart.dispose);
    ThemeMode? modeAtRestart;
    restart.addListener(() => modeAtRestart = appMode);
    DebugDarkModeLock.enter();
    await nextFrame(tester);

    // Act
    restart.restart();
    DebugDarkModeLock.exit();
    await nextFrame(tester);

    // Assert
    expect(modeAtRestart, ThemeMode.light);
    expect(writes, [ThemeMode.dark, ThemeMode.light]);
  });

  group('DebugDarkModeLock turns the app dark while a page is open', () {
    testWidgets('should turn a light app dark and back', (tester) async {
      // Arrange
      useAppThemeMode(ThemeMode.light);

      // Act
      DebugDarkModeLock.enter();
      await nextFrame(tester);
      final modeWhileOpen = appMode;
      DebugDarkModeLock.exit();
      await nextFrame(tester);

      // Assert
      expect(modeWhileOpen, ThemeMode.dark);
      expect(appMode, ThemeMode.light);
      expect(writes, [ThemeMode.dark, ThemeMode.light]);
    });

    testWidgets('should restore only when the last page closes', (
      tester,
    ) async {
      // Arrange
      useAppThemeMode(ThemeMode.system);
      DebugDarkModeLock.enter();
      await nextFrame(tester);
      DebugDarkModeLock.enter();
      await nextFrame(tester);

      // Act
      DebugDarkModeLock.exit();
      await nextFrame(tester);
      final modeWithOnePageOpen = appMode;
      DebugDarkModeLock.exit();
      await nextFrame(tester);

      // Assert
      expect(modeWithOnePageOpen, ThemeMode.dark);
      expect(appMode, ThemeMode.system);
      expect(DebugDarkModeLock.appThemeMode, ThemeMode.system);
    });

    testWidgets('should write nothing for an app that is already dark', (
      tester,
    ) async {
      // Arrange
      useAppThemeMode(ThemeMode.dark);

      // Act
      DebugDarkModeLock.enter();
      await nextFrame(tester);
      DebugDarkModeLock.exit();
      await nextFrame(tester);

      // Assert
      expect(writes, isEmpty);
    });

    testWidgets('should restore the mode the tester picked in the panel', (
      tester,
    ) async {
      // Arrange
      useAppThemeMode(ThemeMode.dark);
      DebugDarkModeLock.enter();
      await nextFrame(tester);

      // Act
      DebugDarkModeLock.setAppThemeMode(ThemeMode.light);
      DebugDarkModeLock.exit();
      await nextFrame(tester);

      // Assert
      expect(appMode, ThemeMode.light);
    });

    testWidgets('should ignore an exit with no page open', (tester) async {
      // Arrange
      useAppThemeMode(ThemeMode.light);

      // Act
      DebugDarkModeLock.exit();
      await nextFrame(tester);

      // Assert
      expect(writes, isEmpty);
    });

    testWidgets('should do nothing when the app gave no reader or writer', (
      tester,
    ) async {
      // Arrange
      DebugDarkModeLock.useThemeMode(read: null, write: null);

      // Act
      DebugDarkModeLock.enter();
      await nextFrame(tester);

      // Assert
      expect(DebugDarkModeLock.appThemeMode, isNull);
      expect(DebugDarkModeLock.readAppThemeMode(), isNull);
    });
  });

  testWidgets('a theme reader that throws should leave the app as it is', (
    tester,
  ) async {
    // Arrange
    final written = <ThemeMode>[];
    DebugDarkModeLock.useThemeMode(
      read: () => throw StateError('not ready'),
      write: written.add,
    );

    // Act
    DebugDarkModeLock.enter();
    await nextFrame(tester);
    DebugDarkModeLock.exit();
    await nextFrame(tester);

    // Assert
    expect(DebugDarkModeLock.readAppThemeMode(), isNull);
    expect(written, isEmpty);
    expect(tester.takeException(), isNull);
  });

  group('debugAppBrightness', () {
    Future<Brightness> brightnessIn(
      WidgetTester tester, {
      Brightness platformBrightness = Brightness.light,
    }) async {
      late Brightness brightness;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(platformBrightness: platformBrightness),
          child: Builder(
            builder: (context) {
              brightness = debugAppBrightness(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return brightness;
    }

    testWidgets("should follow the app's mode from before the panel", (
      tester,
    ) async {
      // Arrange
      useAppThemeMode(ThemeMode.light);
      DebugDarkModeLock.enter();
      await nextFrame(tester);

      // Act
      final brightness = await brightnessIn(tester);

      // Assert
      expect(appMode, ThemeMode.dark);
      expect(brightness, Brightness.light);
    });

    testWidgets("should follow the device when the app's mode is unknown", (
      tester,
    ) async {
      // Arrange

      // Act
      final brightness = await brightnessIn(
        tester,
        platformBrightness: Brightness.dark,
      );

      // Assert
      expect(brightness, Brightness.dark);
    });

    testWidgets('should read the app mode when no page is open', (
      tester,
    ) async {
      // Arrange
      useAppThemeMode(ThemeMode.dark);

      // Act
      final brightness = await brightnessIn(tester);

      // Assert
      expect(brightness, Brightness.dark);
    });
  });
}
