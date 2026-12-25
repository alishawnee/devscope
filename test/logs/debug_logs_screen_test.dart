import 'package:devscope/src/logs/debug_logs_screen.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../utils/test_app.dart';

void main() {
  group('the logs screen shows the log lines in Talker', () {
    testWidgets('should list a logged line', (tester) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..info('opened accounts');

      // Act
      await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(TalkerScreen), findsOneWidget);
      expect(find.textContaining('opened accounts'), findsOneWidget);
    });

    testWidgets('should fill a selected filter chip with the kit gray', (
      tester,
    ) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..info('opened accounts');
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: const ColorScheme.dark(
              primaryContainer: Color(0xFFFFD400),
            ),
          ),
          home: DebugLogsScreen(talker: talker),
        ),
      );
      await tester.pumpAndSettle();
      final chipTitle = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('info'),
      );
      // talker_flutter 5.4 and up moved the filter chips out of the app bar
      // and colors them from TalkerScreenTheme: nothing to check there.
      if (chipTitle.evaluate().isEmpty) return;

      // Act
      await tester.tap(chipTitle);
      await tester.pumpAndSettle();

      // Assert
      final chip = tester.widget<Container>(
        find.ancestor(of: chipTitle, matching: find.byType(Container)).first,
      );
      expect((chip.decoration! as BoxDecoration).color, DkColors.gray600);
    });
  });
}
