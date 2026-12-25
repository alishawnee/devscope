import 'package:devscope/src/logs/debug_logs_screen.dart';
import 'package:devscope/src/logs/debug_logs_search_field.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../utils/test_app.dart';

void main() {
  final searchField = find.byType(EditableText);

  Future<void> openLogs(WidgetTester tester) async {
    final talker = Talker(settings: TalkerSettings(useConsoleLogs: false))
      ..info('opened accounts')
      ..info('opened cards');
    await tester.pumpWidget(TestApp(home: DebugLogsScreen(talker: talker)));
    await tester.pumpAndSettle();
  }

  void copy(WidgetTester tester, String? text) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' && text != null
          ? {'text': text}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  }

  String searchText(WidgetTester tester) =>
      tester.state<EditableTextState>(searchField).textEditingValue.text;

  group('the paste button', () {
    testWidgets('should search for the copied text', (tester) async {
      // Arrange
      copy(tester, ' accounts\n');
      await openLogs(tester);

      // Act
      await tester.tap(find.byKey(DebugLogsSearchField.pasteKey));
      await tester.pumpAndSettle();

      // Assert
      expect(searchText(tester), 'accounts');
      expect(find.textContaining('opened cards'), findsNothing);
    });

    testWidgets('should stay above the keyboard', (tester) async {
      // Arrange
      await openLogs(tester);
      final screenHeight = tester.getSize(find.byType(DebugLogsScreen)).height;

      // Act
      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.reset);
      await tester.pumpAndSettle();

      // Assert
      expect(
        tester.getBottomLeft(find.byKey(DebugLogsSearchField.pasteKey)).dy,
        lessThanOrEqualTo(screenHeight - 300),
      );
    });

    testWidgets('should leave room for the last line of the list', (
      tester,
    ) async {
      // Arrange

      // Act
      await openLogs(tester);

      // Assert
      final screenHeight = tester.getSize(find.byType(DebugLogsScreen)).height;
      final buttonTop = tester
          .getTopLeft(find.byKey(DebugLogsSearchField.pasteKey))
          .dy;
      expect(
        MediaQuery.paddingOf(tester.element(find.byType(TalkerScreen))).bottom,
        greaterThanOrEqualTo(screenHeight - buttonTop),
      );
    });

    testWidgets('should keep the search when nothing is copied', (
      tester,
    ) async {
      // Arrange
      copy(tester, null);
      await openLogs(tester);
      await tester.enterText(searchField, 'cards');
      await tester.pumpAndSettle();

      // Act
      await tester.tap(find.byKey(DebugLogsSearchField.pasteKey));
      await tester.pumpAndSettle();

      // Assert
      expect(searchText(tester), 'cards');
    });
  });

  group('a press on the search field', () {
    testWidgets('should open the keyboard on a tap', (tester) async {
      // Arrange
      await openLogs(tester);

      // Act
      await tester.tap(searchField);
      await tester.pumpAndSettle();

      // Assert
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('should open no menu on a long press or a double tap', (
      tester,
    ) async {
      // Arrange
      copy(tester, 'copied');
      await openLogs(tester);
      await tester.enterText(searchField, 'accounts');
      await tester.pumpAndSettle();
      final word = tester.getTopLeft(searchField) + const Offset(12, 8);

      // Act
      await tester.longPressAt(word);
      await tester.pumpAndSettle();
      await tester.tapAt(word);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(word);
      await tester.pumpAndSettle();
      // The padding of the field, above its text.
      await tester.longPressAt(
        tester.getTopLeft(searchField) + const Offset(12, -4),
      );
      await tester.pumpAndSettle();

      // Assert
      expect(tester.takeException(), isNull);
      expect(
        tester
            .state<EditableTextState>(searchField)
            .selectionOverlay
            ?.toolbarIsVisible,
        isNot(isTrue),
      );
      expect(searchText(tester), 'accounts');
    });

    testWidgets('should still clear the search with its button', (
      tester,
    ) async {
      // Arrange
      await openLogs(tester);
      await tester.enterText(searchField, 'accounts');
      await tester.pumpAndSettle();
      final clearButton = find.byTooltip('Clear search');
      // Talker's older versions have another clear button or none.
      if (clearButton.evaluate().isEmpty) return;

      // Act
      await tester.tap(clearButton);
      await tester.pumpAndSettle();

      // Assert
      expect(searchText(tester), isEmpty);
    });
  });
}
