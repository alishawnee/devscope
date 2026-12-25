import 'package:devscope/src/state/debug_state_inspector_screen.dart';
import 'package:devscope/src/state/debug_state_log.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  late DebugStateLog stateLog;

  setUp(() {
    stateLog = DebugStateLog()
      ..recordValue(Object(), label: 'CartCubit', value: '2 items')
      ..recordValue(Object(), label: 'ProfileBloc', value: 'signed in')
      ..recordError(Object(), label: 'WalletBloc', error: 'timed out');
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(430, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TestApp(home: DebugStateInspectorScreen(stateLog: stateLog)),
    );
    await tester.pumpAndSettle();
  }

  group('the State inspector searches and filters the state', () {
    testWidgets('should keep only the state whose name matches', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.enterText(find.byType(TextField), 'cart');
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('CartCubit'), findsOneWidget);
      expect(find.text('ProfileBloc'), findsNothing);
    });

    testWidgets('should keep only the state whose value matches', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.enterText(find.byType(TextField), 'SIGNED');
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('ProfileBloc'), findsOneWidget);
      expect(find.text('CartCubit'), findsNothing);
    });

    testWidgets('should keep only the state of the chosen status', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.text(DebugStateStatus.error.label));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('WalletBloc'), findsOneWidget);
      expect(find.text('CartCubit'), findsNothing);
      expect(find.text('ProfileBloc'), findsNothing);
    });
  });
}
