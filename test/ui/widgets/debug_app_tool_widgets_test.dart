import 'package:devscope/devscope.dart';
import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// An app's own tool page, dark while it is open.
class _AppTool extends StatefulWidget {
  const _AppTool();

  @override
  State<_AppTool> createState() => _AppToolState();
}

class _AppToolState extends State<_AppTool> with DebugDarkModeWhileOpen {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

// The widgets the kit exports for an app's own tools.
void main() {
  group('DebugChoiceChips picks one of the choices', () {
    testWidgets('should report the tapped choice', (tester) async {
      // Arrange
      final picked = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: DkTheme.panel(),
          home: Scaffold(
            body: DebugChoiceChips<int>(
              choices: const [1, 2, 3],
              selectedChoice: 1,
              labelOf: (choice) => '$choice s',
              onSelected: picked.add,
            ),
          ),
        ),
      );

      // Act
      await tester.tap(find.text('3 s'));

      // Assert
      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
      expect(picked, [3]);
      expect(chips.map((chip) => chip.selected), [true, false, false]);
    });
  });

  group('DebugConfirmSheet answers whether to go on', () {
    /// Opens the sheet, taps [label] and returns the sheet's answer.
    Future<bool?> answerAfterTapping(WidgetTester tester, String label) async {
      bool? answer;
      await tester.pumpWidget(
        MaterialApp(
          theme: DkTheme.panel(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  answer = await showModalBottomSheet<bool>(
                    context: context,
                    builder: (_) => const DebugConfirmSheet(
                      title: 'Clear the logs?',
                      message: 'Every line is deleted.',
                      confirmLabel: 'Clear',
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      return answer;
    }

    testWidgets('should answer true when confirmed', (tester) async {
      // Arrange

      // Act
      final answer = await answerAfterTapping(tester, 'Clear');

      // Assert
      expect(answer, isTrue);
    });

    testWidgets('should answer nothing when cancelled', (tester) async {
      // Arrange

      // Act
      final answer = await answerAfterTapping(tester, 'Cancel');

      // Assert
      expect(answer, isNull);
      expect(find.text('Clear the logs?'), findsNothing);
    });
  });

  group('DebugDarkModeWhileOpen darkens the app while a tool is open', () {
    testWidgets('should turn the app dark and back to its own mode', (
      tester,
    ) async {
      // Arrange
      var themeMode = ThemeMode.light;
      DebugDarkModeLock.useThemeMode(
        read: () => themeMode,
        write: (mode) => themeMode = mode,
      );
      addTearDown(DebugDarkModeLock.reset);

      // Act
      await tester.pumpWidget(const _AppTool());
      await tester.pump();
      final whileOpen = themeMode;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      // Assert
      expect(whileOpen, ThemeMode.dark);
      expect(themeMode, ThemeMode.light);
    });
  });
}
