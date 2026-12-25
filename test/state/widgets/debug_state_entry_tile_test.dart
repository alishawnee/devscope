import 'package:devscope/src/state/debug_state_log.dart';
import 'package:devscope/src/state/widgets/debug_state_entry_tile.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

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

  Future<void> pumpTile(
    WidgetTester tester,
    DebugStateEntry entry, {
    VoidCallback? onTap,
  }) => tester.pumpWidget(
    TestApp(
      home: Scaffold(
        body: DebugStateEntryTile(entry: entry, onTap: onTap ?? () {}),
      ),
    ),
  );

  group('DebugStateEntryTile summarises one piece of state', () {
    testWidgets('should show the label, latest value, status and count', (
      tester,
    ) async {
      // Arrange
      final entry = entryWith([
        DebugStateChange(
          at: DateTime(2026, 12, 8, 10, 30),
          status: DebugStateStatus.loading,
          summary: 'Loading',
        ),
        DebugStateChange(
          at: DateTime(2026, 12, 8, 10, 31),
          status: DebugStateStatus.error,
          summary: 'StateError: no account',
        ),
      ]);

      // Act
      await pumpTile(tester, entry);

      // Assert
      expect(find.text('balanceProvider'), findsOneWidget);
      expect(find.text('StateError: no account'), findsOneWidget);
      expect(find.text('Error · 2x'), findsOneWidget);
      final dot = tester.widget<Icon>(find.byIcon(Icons.circle));
      expect(dot.color, DkColors.error);
    });

    testWidgets('should show loading and no value for a state with no change', (
      tester,
    ) async {
      // Arrange
      final entry = entryWith([]);

      // Act
      await pumpTile(tester, entry);

      // Assert
      expect(find.text('Loading · 0x'), findsOneWidget);
      expect(find.text(''), findsOneWidget);
    });

    testWidgets('should call onTap when tapped', (tester) async {
      // Arrange
      var tapCount = 0;
      await pumpTile(tester, entryWith([]), onTap: () => tapCount++);

      // Act
      await tester.tap(find.byType(DebugStateEntryTile));

      // Assert
      expect(tapCount, 1);
    });
  });

  group('debugStateStatusColor', () {
    test('should give each status its own colour', () {
      // Arrange

      // Act
      final colors = {
        for (final status in DebugStateStatus.values)
          status: debugStateStatusColor(status),
      };

      // Assert
      expect(colors, {
        DebugStateStatus.data: DkColors.success,
        DebugStateStatus.loading: DkColors.warning,
        DebugStateStatus.error: DkColors.error,
        DebugStateStatus.disposed: DkColors.gray500,
      });
    });
  });
}
