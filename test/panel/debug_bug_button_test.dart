import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    DebugPanelAttacher.removeBugButton();
    DevScope.reset();
  });

  group('the bug button opens the debug home', () {
    testWidgets('should open the home and hide itself when tapped', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = GlobalKey<NavigatorState>();
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          currentRouteLocation: () => '/home',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('app screen')),
        ),
      );
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.byIcon(Icons.bug_report_rounded));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsOneWidget);
      expect(find.byIcon(Icons.bug_report_rounded), findsNothing);
    });

    testWidgets('should show the button again when the home closes', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('app screen')),
        ),
      );
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.bug_report_rounded));
      await tester.pumpAndSettle();

      // Act
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(find.byIcon(Icons.bug_report_rounded), findsOneWidget);
    });

    testWidgets('should keep the screen now when opened without the button', (
      tester,
    ) async {
      // Arrange
      var route = '/home';
      final navigatorKey = GlobalKey<NavigatorState>();
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          currentRouteLocation: () => route,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Scaffold(body: Text('app screen')),
        ),
      );
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();
      DebugPanelAttacher.removeBugButton();
      route = '/accounts';

      // Act
      unawaited(DebugPanelAttacher.openPanel());
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsOneWidget);
      expect(DebugPanelSnapshot.latest?.routeLocation, '/accounts');
    });

    testWidgets('should show the button again after the app restarts', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        DebugAppRestartScope(
          builder: () => MaterialApp(
            navigatorKey: navigatorKey,
            home: const Scaffold(body: Text('app screen')),
          ),
        ),
      );
      DevScope.attach(navigatorKey);
      await tester.pumpAndSettle();

      // Act
      DebugAppRestart.instance.restart();
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('app screen'), findsOneWidget);
      expect(find.byIcon(Icons.bug_report_rounded), findsOneWidget);
    });
  });

  group('the bug button keeps clear of the text start', () {
    testWidgets('should start at the right edge in a left-to-right app', (
      tester,
    ) async {
      // Arrange
      final textDirection = ValueNotifier(TextDirection.ltr);

      // Act
      await _pumpAppWithButton(tester, textDirection);

      // Assert
      expect(_buttonLeft(tester), greaterThan(_screenWidth / 2));
    });

    testWidgets('should start at the left edge in a right-to-left app', (
      tester,
    ) async {
      // Arrange
      final textDirection = ValueNotifier(TextDirection.rtl);

      // Act
      await _pumpAppWithButton(tester, textDirection);

      // Assert
      expect(_buttonLeft(tester), lessThan(_screenWidth / 2));
    });

    testWidgets('should keep its spot when the language changes', (
      tester,
    ) async {
      // Arrange
      final textDirection = ValueNotifier(TextDirection.ltr);
      await _pumpAppWithButton(tester, textDirection);
      final spotBefore = tester.getTopLeft(_buttonFinder.first);

      // Act
      textDirection.value = TextDirection.rtl;
      await tester.pumpAndSettle();

      // Assert
      expect(tester.getTopLeft(_buttonFinder.first), spotBefore);
    });

    testWidgets('should keep a dragged spot when the language changes', (
      tester,
    ) async {
      // Arrange
      final textDirection = ValueNotifier(TextDirection.ltr);
      await _pumpAppWithButton(tester, textDirection);
      await tester.drag(_buttonFinder.first, const Offset(-300, 100));
      await tester.pumpAndSettle();
      final draggedSpot = tester.getTopLeft(_buttonFinder.first);

      // Act
      textDirection.value = TextDirection.rtl;
      await tester.pumpAndSettle();

      // Assert
      expect(tester.getTopLeft(_buttonFinder.first), draggedSpot);
    });
  });

  group('the bug button follows the finger', () {
    testWidgets('should move as far as the finger in small steps', (
      tester,
    ) async {
      // Arrange
      await _pumpAppWithButton(tester, ValueNotifier(TextDirection.ltr));
      final spotBefore = tester.getTopLeft(_buttonFinder.first);
      final gesture = await tester.startGesture(
        tester.getCenter(_buttonFinder.first),
      );

      // Act
      for (var step = 0; step < 10; step++) {
        await gesture.moveBy(const Offset(-10, 5));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      // Assert
      expect(
        tester.getTopLeft(_buttonFinder.first),
        spotBefore + const Offset(-100, 50),
      );
    });

    testWidgets('should keep every move that arrives within one frame', (
      tester,
    ) async {
      // Arrange
      await _pumpAppWithButton(tester, ValueNotifier(TextDirection.ltr));
      final spotBefore = tester.getTopLeft(_buttonFinder.first);
      final gesture = await tester.startGesture(
        tester.getCenter(_buttonFinder.first),
      );

      // Act
      for (var step = 0; step < 10; step++) {
        await gesture.moveBy(const Offset(-10, 5));
      }
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      // Assert
      expect(
        tester.getTopLeft(_buttonFinder.first),
        spotBefore + const Offset(-100, 50),
      );
    });

    testWidgets('should not open the home after a short drag', (tester) async {
      // Arrange
      await _pumpAppWithButton(tester, ValueNotifier(TextDirection.ltr));
      final gesture = await tester.startGesture(
        tester.getCenter(_buttonFinder.first),
      );

      // Act
      await gesture.moveBy(const Offset(-6, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-6, 0));
      await gesture.up();
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
    });
  });

  group('the bug button stays on the screen', () {
    testWidgets('should move back inside when the screen gets smaller', (
      tester,
    ) async {
      // Arrange
      await _pumpAppWithButton(tester, ValueNotifier(TextDirection.ltr));

      // Act
      tester.view.physicalSize = const Size(400, 300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();

      // Assert
      final buttonRect = tester.getRect(_buttonFinder.first);
      expect(buttonRect.right, lessThanOrEqualTo(400));
      expect(buttonRect.bottom, lessThanOrEqualTo(300));
    });
  });

  group('the bug button follows the panel without breaking a build', () {
    testWidgets('should not fail when the panel state changes in a build', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = await _pumpAppWithButton(
        tester,
        ValueNotifier(TextDirection.ltr),
      );

      // Act
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) => _PanelStateChangingScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(tester.takeException(), isNull);
      expect(DebugPanelState.isOpen.value, isFalse);
    });
  });

  testWidgets('should wait for a screen size before it takes its place', (
    tester,
  ) async {
    // Arrange
    final screenSize = ValueNotifier(Size.zero);
    addTearDown(screenSize.dispose);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) => ValueListenableBuilder(
          valueListenable: screenSize,
          builder: (context, size, _) => MediaQuery(
            data: MediaQuery.of(context).copyWith(size: size),
            child: child!,
          ),
        ),
        home: const Scaffold(body: Text('app screen')),
      ),
    );
    DevScope.attach(navigatorKey);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bug_report_rounded), findsNothing);

    // Act
    screenSize.value = const Size(800, 600);
    await tester.pumpAndSettle();

    // Assert
    expect(_buttonLeft(tester), 800 - 52 - 12);
  });
}

const double _screenWidth = 800;

final Finder _buttonFinder = find.ancestor(
  of: find.byIcon(Icons.bug_report_rounded),
  matching: find.byType(Material),
);

double _buttonLeft(WidgetTester tester) =>
    tester.getTopLeft(_buttonFinder.first).dx;

Future<GlobalKey<NavigatorState>> _pumpAppWithButton(
  WidgetTester tester,
  ValueNotifier<TextDirection> textDirection,
) async {
  final navigatorKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    ValueListenableBuilder(
      valueListenable: textDirection,
      builder: (context, direction, _) => MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) =>
            Directionality(textDirection: direction, child: child!),
        home: const Scaffold(body: Text('app screen')),
      ),
    ),
  );
  DevScope.attach(navigatorKey);
  await tester.pumpAndSettle();
  return navigatorKey;
}

/// Opens and closes the panel state while it builds, as a crash recorded
/// mid-build or a quick action that navigates does.
class _PanelStateChangingScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    DebugPanelState.isOpen.value = true;
    DebugPanelState.isOpen.value = false;
    return const Text('next screen');
  }
}
