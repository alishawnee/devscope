import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<bool> capturingValues;

  void recordCapturing() =>
      capturingValues.add(DebugPanelOpener.isCapturing.value);

  setUp(() {
    capturingValues = [];
    DebugPanelOpener.isCapturing.addListener(recordCapturing);
  });

  tearDown(() {
    DebugPanelOpener.isCapturing.removeListener(recordCapturing);
    DevScope.reset();
  });

  void configureKit({
    String Function()? currentRoute,
    bool capturesScreenshots = true,
  }) {
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        currentRouteLocation: currentRoute,
        capturesScreenshots: capturesScreenshots,
      ),
    );
  }

  Future<NavigatorState> pumpApp(WidgetTester tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('app screen')),
      ),
    );
    return navigatorKey.currentState!;
  }

  group('DebugPanelOpener.open with the kit on', () {
    testWidgets('should keep the route and a snapshot, then open the home', (
      tester,
    ) async {
      // Arrange
      configureKit(currentRoute: () => '/accounts');
      final navigator = await pumpApp(tester);

      // Act
      unawaited(DebugPanelOpener.open(navigator));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsOneWidget);
      expect(DebugPanelSnapshot.latest?.routeLocation, '/accounts');
      expect(DebugCurrentRoute.location, '/accounts');
    });

    testWidgets('should keep "unknown" when the app gives no route', (
      tester,
    ) async {
      // Arrange
      configureKit();
      final navigator = await pumpApp(tester);

      // Act
      unawaited(DebugPanelOpener.open(navigator));
      await tester.pumpAndSettle();

      // Assert
      expect(DebugPanelSnapshot.latest?.routeLocation, 'unknown');
      expect(DebugPanelSnapshot.latest?.screenshot, isNull);
    });

    testWidgets('should mark capturing for the capture, then clear it', (
      tester,
    ) async {
      // Arrange
      configureKit(currentRoute: () => '/accounts');
      final navigator = await pumpApp(tester);

      // Act
      unawaited(DebugPanelOpener.open(navigator));
      final isCapturingRightAway = DebugPanelOpener.isCapturing.value;
      await tester.pumpAndSettle();

      // Assert
      expect(isCapturingRightAway, isTrue);
      expect(capturingValues, [true, false]);
      expect(DebugPanelOpener.isCapturing.value, isFalse);
    });

    testWidgets('should ignore a second open while the first is capturing', (
      tester,
    ) async {
      // Arrange
      configureKit(currentRoute: () => '/accounts');
      final navigator = await pumpApp(tester);
      unawaited(DebugPanelOpener.open(navigator));

      // Act
      unawaited(DebugPanelOpener.open(navigator));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsOneWidget);
      expect(capturingValues, [true, false]);
    });

    testWidgets('should open without a capture when screenshots are off', (
      tester,
    ) async {
      // Arrange
      configureKit(currentRoute: () => '/accounts', capturesScreenshots: false);
      final navigator = await pumpApp(tester);

      // Act
      unawaited(DebugPanelOpener.open(navigator));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsOneWidget);
      expect(capturingValues, isEmpty);
      expect(DebugPanelSnapshot.latest?.routeLocation, '/accounts');
      expect(DebugPanelSnapshot.latest?.screenshot, isNull);
    });

    testWidgets('should do nothing while the panel is already open', (
      tester,
    ) async {
      // Arrange
      configureKit(currentRoute: () => '/accounts');
      final navigator = await pumpApp(tester);
      DebugPanelState.markOpening();

      // Act
      await DebugPanelOpener.open(navigator);
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(DebugPanelSnapshot.latest, isNull);
      expect(capturingValues, isEmpty);
    });
  }, skip: !DebugKit.isEnabled);

  // DebugKit.isEnabled is a compile-time constant, on in tests: this group
  // runs only with `flutter test --dart-define=DEBUG_KIT=false`.
  group('DebugPanelOpener.open with the kit off', () {
    testWidgets('should do nothing with the kit off', (tester) async {
      // Arrange
      configureKit(currentRoute: () => '/accounts');
      final navigator = await pumpApp(tester);

      // Act
      await DebugPanelOpener.open(navigator);
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(DebugPanelSnapshot.latest, isNull);
      expect(DebugCurrentRoute.location, isNull);
      expect(capturingValues, isEmpty);
    }, skip: DebugKit.isEnabled);
  });
}
