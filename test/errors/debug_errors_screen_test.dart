import 'package:devscope/src/errors/debug_errors_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../utils/test_app.dart';

void main() {
  group('the errors screen lists the recorded errors', () {
    testWidgets('should say so when no error was recorded', (tester) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));

      // Act
      await tester.pumpWidget(TestApp(home: DebugErrorsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('No errors recorded.'), findsOneWidget);
    });

    testWidgets('should show a logged error with its message', (tester) async {
      // Arrange
      final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
        ..error('balance failed', StateError('no account'));

      // Act
      await tester.pumpWidget(TestApp(home: DebugErrorsScreen(talker: talker)));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('balance failed'), findsOneWidget);
      expect(find.textContaining('no account'), findsOneWidget);
    });
  });
}
