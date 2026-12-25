import 'package:devscope/src/crashes/debug_crash.dart';
import 'package:devscope/src/crashes/widgets/debug_crash_tile.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpTile(
    WidgetTester tester,
    DebugCrash crash, {
    VoidCallback? onTap,
  }) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: DebugCrashTile(crash: crash, onTap: onTap ?? () {}),
        ),
      ),
    );
  }

  group('DebugCrashTile', () {
    testWidgets('should show the error type, message, time and screen', (
      tester,
    ) async {
      // Arrange
      final crash = _crash();
      final localTime = crash.at.toLocal().toString().split('.').first;

      // Act
      await pumpTile(tester, crash);

      // Assert
      expect(find.text('StateError'), findsOneWidget);
      expect(find.text('Bad state: no element'), findsOneWidget);
      expect(find.text('$localTime · /accounts'), findsOneWidget);
    });

    testWidgets('should say how often it repeated and that it is old', (
      tester,
    ) async {
      // Arrange
      final crash = _crash(occurrences: 3, isFromPreviousRun: true);

      // Act
      await pumpTile(tester, crash);

      // Assert
      expect(
        find.textContaining('/accounts · 3 times · previous run'),
        findsOneWidget,
      );
    });

    testWidgets('should not count a crash that happened once', (tester) async {
      // Arrange
      final crash = _crash();

      // Act
      await pumpTile(tester, crash);

      // Assert
      expect(find.textContaining('times'), findsNothing);
      expect(find.textContaining('previous run'), findsNothing);
    });

    testWidgets('should report a tap', (tester) async {
      // Arrange
      var tapCount = 0;
      await pumpTile(tester, _crash(), onTap: () => tapCount++);

      // Act
      await tester.tap(find.text('StateError'));

      // Assert
      expect(tapCount, 1);
    });
  });
}

DebugCrash _crash({int occurrences = 1, bool isFromPreviousRun = false}) =>
    DebugCrash(
      id: 'crash-1',
      at: DateTime.utc(2026, 3, 1, 10, 30, 15, 250),
      source: DebugCrashSource.flutter,
      errorType: 'StateError',
      message: 'Bad state: no element',
      stackTrace: '#0 main (package:app/main.dart:1)',
      routeLocation: '/accounts',
      timelineLines: const [],
      occurrences: occurrences,
      isFromPreviousRun: isFromPreviousRun,
    );
