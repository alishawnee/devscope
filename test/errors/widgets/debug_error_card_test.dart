import 'package:devscope/src/errors/debug_error_entry.dart';
import 'package:devscope/src/errors/widgets/debug_error_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, DebugErrorEntry entry) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: SingleChildScrollView(child: DebugErrorCard(entry: entry)),
        ),
      ),
    );
  }

  group('DebugErrorCard', () {
    testWidgets('should show the kind, time, message and details', (
      tester,
    ) async {
      // Arrange
      final entry = _entry(
        exceptionText: 'StateError: no element',
        stackTraceText: '#0 main (package:app/main.dart:1)',
      );

      // Act
      await pumpCard(tester, entry);

      // Assert
      expect(
        find.text('Logged error · ${entry.time.toLocal()}'),
        findsOneWidget,
      );
      expect(find.text('Loading the balance failed'), findsOneWidget);
      expect(find.text('StateError: no element'), findsOneWidget);
      expect(find.text('#0 main (package:app/main.dart:1)'), findsOneWidget);
    });

    testWidgets('should show only the message when it has no details', (
      tester,
    ) async {
      // Arrange
      final entry = _entry();

      // Act
      await pumpCard(tester, entry);

      // Assert
      expect(find.text('Loading the balance failed'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
    });

    testWidgets('should copy the whole entry and say so', (tester) async {
      // Arrange
      final entry = _entry(exceptionText: 'StateError: no element');
      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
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
      await pumpCard(tester, entry);

      // Act
      await tester.tap(find.byTooltip('Copy error'));
      await tester.pump();

      // Assert
      expect(copiedText, entry.toCopyText());
      expect(find.text('Error copied'), findsOneWidget);
    });
  });
}

DebugErrorEntry _entry({String? exceptionText, String? stackTraceText}) =>
    DebugErrorEntry(
      kind: 'Logged error',
      message: 'Loading the balance failed',
      time: DateTime.utc(2026, 3, 1, 10),
      exceptionText: exceptionText,
      stackTraceText: stackTraceText,
    );
