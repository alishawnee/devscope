import 'package:devscope/src/state/debug_state_details_screen.dart';
import 'package:devscope/src/state/debug_state_log.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  DebugStateEntry entryWith(List<DebugStateChange> changes) {
    final entry = DebugStateEntry(
      label: 'balanceProvider',
      firstSeenAt: DateTime(2026, 12, 8, 10),
    );
    entry.changes.addAll(changes);
    entry.updateCount = changes.length;
    return entry;
  }

  final loadingChange = DebugStateChange(
    at: DateTime(2026, 12, 8, 10, 30, 1),
    status: DebugStateStatus.loading,
    summary: 'Loading',
  );
  final dataChange = DebugStateChange(
    at: DateTime(2026, 12, 8, 10, 30, 2),
    status: DebugStateStatus.data,
    summary: 'Balance(amount: 25000)',
  );
  final errorChange = DebugStateChange(
    at: DateTime(2026, 12, 8, 10, 30, 3),
    status: DebugStateStatus.error,
    summary: 'StateError: no account',
    stackTrace: '#0 BalanceRepository.load',
  );

  group('DebugStateDetailsScreen shows the last values', () {
    testWidgets('should show the label and how often the state changed', (
      tester,
    ) async {
      // Arrange
      final entry = entryWith([loadingChange, dataChange]);

      // Act
      await tester.pumpWidget(
        TestApp(home: DebugStateDetailsScreen(entry: entry)),
      );

      // Assert
      expect(find.text('balanceProvider'), findsOneWidget);
      expect(find.textContaining('Changed 2 times since'), findsOneWidget);
    });

    testWidgets('should list the newest value first', (tester) async {
      // Arrange
      final entry = entryWith([loadingChange, dataChange]);

      // Act
      await tester.pumpWidget(
        TestApp(home: DebugStateDetailsScreen(entry: entry)),
      );

      // Assert
      final newest = tester.getTopLeft(find.text('Data · 10:30:02.000'));
      final oldest = tester.getTopLeft(find.text('Loading · 10:30:01.000'));
      expect(newest.dy, lessThan(oldest.dy));
      expect(find.text('Balance(amount: 25000)'), findsOneWidget);
    });

    testWidgets('should show a stack trace only for a change that has one', (
      tester,
    ) async {
      // Arrange
      final entry = entryWith([dataChange, errorChange]);

      // Act
      await tester.pumpWidget(
        TestApp(home: DebugStateDetailsScreen(entry: entry)),
      );

      // Assert
      expect(find.text('Stack trace'), findsOneWidget);
      expect(find.text('#0 BalanceRepository.load'), findsOneWidget);
    });

    testWidgets('should list no value for a state with no changes', (
      tester,
    ) async {
      // Arrange
      final entry = entryWith([]);

      // Act
      await tester.pumpWidget(
        TestApp(home: DebugStateDetailsScreen(entry: entry)),
      );

      // Assert
      expect(find.textContaining('Changed 0 times since'), findsOneWidget);
      expect(find.byTooltip('Copy this value'), findsNothing);
    });
  });

  group('DebugStateDetailsScreen copies a value', () {
    testWidgets('should copy the tapped value and confirm it', (tester) async {
      // Arrange
      final copiedTexts = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedTexts.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final entry = entryWith([loadingChange, dataChange]);
      await tester.pumpWidget(
        TestApp(home: DebugStateDetailsScreen(entry: entry)),
      );

      // Act
      await tester.tap(find.byTooltip('Copy this value').first);
      await tester.pump();

      // Assert
      expect(copiedTexts, ['Balance(amount: 25000)']);
      expect(find.text('Value copied'), findsOneWidget);
    });
  });
}
