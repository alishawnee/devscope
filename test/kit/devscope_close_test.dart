import 'package:devscope/devscope.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    DebugPanelAttacher.removeBugButton();
    DevScope.reset();
  });

  group('close takes the tester back to the app screen', () {
    testWidgets('should close the home', (tester) async {
      // Arrange
      await _pumpAppWithPanelOpen(tester);

      // Act
      DevScope.close();
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(find.text('app screen'), findsOneWidget);
      expect(DevScope.isOpen.value, isFalse);
    });

    testWidgets('should close a tool opened above the home too', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = await _pumpAppWithPanelOpen(tester);
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) => const Scaffold(body: Text('a tool')),
        ),
      );
      await tester.pumpAndSettle();

      // Act
      DevScope.close();
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('a tool'), findsNothing);
      expect(find.byType(DebugHomeScreen), findsNothing);
      expect(find.text('app screen'), findsOneWidget);
    });

    testWidgets('should leave the app screens alone when the panel is shut', (
      tester,
    ) async {
      // Arrange
      final navigatorKey = await _pumpApp(tester);
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) => const Scaffold(body: Text('second screen')),
        ),
      );
      await tester.pumpAndSettle();

      // Act
      DevScope.close();
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('second screen'), findsOneWidget);
    });
  });

  group('isOpen tells the app when the panel opens', () {
    testWidgets('should turn true as soon as the bug button is tapped', (
      tester,
    ) async {
      // Arrange
      await _pumpApp(tester);
      final values = <bool>[];
      void recordValue() => values.add(DevScope.isOpen.value);
      DevScope.isOpen.addListener(recordValue);
      addTearDown(() => DevScope.isOpen.removeListener(recordValue));

      // Act
      await tester.tap(find.byIcon(Icons.bug_report_rounded));
      await tester.pumpAndSettle();

      // Assert
      expect(values.first, isTrue);
      expect(DevScope.isOpen.value, isTrue);
    });
  });
}

Future<GlobalKey<NavigatorState>> _pumpApp(WidgetTester tester) async {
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
  return navigatorKey;
}

Future<GlobalKey<NavigatorState>> _pumpAppWithPanelOpen(
  WidgetTester tester,
) async {
  final navigatorKey = await _pumpApp(tester);
  await tester.tap(find.byIcon(Icons.bug_report_rounded));
  await tester.pumpAndSettle();
  return navigatorKey;
}
