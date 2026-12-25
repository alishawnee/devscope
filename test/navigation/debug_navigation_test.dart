import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/navigation/debug_navigation_screen.dart';
import 'package:devscope/src/navigation/debug_route_location.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../utils/test_app.dart';

void main() {
  group('validateDebugRouteLocation accepts in-app paths only', () {
    final cases = <String, bool>{
      '/home': true,
      '/statements/preview?account=1': true,
      'home': false,
      'https://example.com/home': false,
      '//example.com/home': false,
    };
    for (final testCase in cases.entries) {
      test(
        'should ${testCase.value ? 'accept' : 'refuse'} ${testCase.key}',
        () {
          // Arrange

          // Act
          final error = validateDebugRouteLocation(testCase.key);

          // Assert
          expect(error == null, testCase.value);
        },
      );
    }
  });

  testWidgets('should open when the app cannot give its route stack', (
    tester,
  ) async {
    // Arrange
    DebugKitRuntime.use(
      DevScopeConfig(
        routeStack: () => throw StateError('no router yet'),
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
      ),
    );
    addTearDown(DebugKitRuntime.reset);

    // Act
    await tester.pumpWidget(const TestApp(home: DebugNavigationScreen()));
    await tester.pumpAndSettle();

    // Assert
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('could not give it', findRichText: true),
      findsOneWidget,
    );
  });

  group('the navigation screen opens a typed location', () {
    testWidgets('should open the typed location', (tester) async {
      // Arrange
      final openedLocations = <String>[];
      await tester.pumpWidget(
        TestApp(
          home: DebugNavigationScreen(
            openLocation: (context, location) async =>
                openedLocations.add(location),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '/home/my-businesses');

      // Act
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Assert
      expect(openedLocations, ['/home/my-businesses']);
    });

    testWidgets('should say so when the app fails to open it', (tester) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
      DebugKitRuntime.use(DevScopeConfig(talker: talker));
      addTearDown(DebugKitRuntime.reset);
      await tester.pumpWidget(
        TestApp(
          home: DebugNavigationScreen(
            openLocation: (context, location) => throw StateError('no route'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '/nowhere');

      // Act
      await tester.tap(find.text('Open'));
      await tester.pump();

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.textContaining('could not open it'), findsOneWidget);
      expect(talker.history, hasLength(1));
    });

    testWidgets('should show an error and open nothing for a bad location', (
      tester,
    ) async {
      // Arrange
      final openedLocations = <String>[];
      await tester.pumpWidget(
        TestApp(
          home: DebugNavigationScreen(
            openLocation: (context, location) async =>
                openedLocations.add(location),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'home');

      // Act
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Assert
      expect(openedLocations, isEmpty);
      expect(find.text('Start with /, such as /home'), findsOneWidget);
    });
  });
}
