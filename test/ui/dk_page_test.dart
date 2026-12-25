import 'dart:async';

import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_page.dart';
import 'package:devscope/src/ui/dk_tokens.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  group('DkPanelPage', () {
    testWidgets('should show its title, actions and body in the dark theme', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        TestApp(
          home: DkPanelPage(
            title: const Text('Logs'),
            actions: [
              IconButton(icon: const Icon(Icons.share), onPressed: () {}),
            ],
            body: const Text('body'),
          ),
        ),
      );

      // Assert
      expect(find.text('Logs'), findsOneWidget);
      expect(find.byIcon(Icons.share), findsOneWidget);
      expect(
        Theme.of(tester.element(find.text('body'))).brightness,
        Brightness.dark,
      );
    });

    testWidgets('should lay out left to right in a right-to-left app', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        const TestApp(
          locale: Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: DkPanelPage(title: Text('Logs'), body: Text('body')),
          ),
        ),
      );

      // Assert
      expect(
        Directionality.of(tester.element(find.text('body'))),
        TextDirection.ltr,
      );
    });
  });

  group('DkBottomSheet', () {
    testWidgets('should stay above the keyboard', (tester) async {
      // Arrange
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const TestApp(home: Scaffold(body: Text('app'))));
      unawaited(
        DkBottomSheet.show<void>(
          context: tester.element(find.text('app')),
          isScrollControlled: true,
          child: const SizedBox(height: 200, child: Text('sheet')),
        ),
      );
      await tester.pumpAndSettle();

      // Act
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      // Assert
      final sheet = find.ancestor(
        of: find.text('sheet'),
        matching: find.byType(DebugPanelShell),
      );
      expect(tester.getBottomLeft(sheet).dy, 800 - 300);
    });

    testWidgets('should show its child and return the value it pops', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(const TestApp(home: Scaffold(body: Text('app'))));
      final context = tester.element(find.text('app'));

      // Act
      final result = DkBottomSheet.show<String>(
        context: context,
        child: Builder(
          builder: (sheetContext) => TextButton(
            onPressed: () => Navigator.of(sheetContext).pop('picked'),
            child: const Text('Pick'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final isInShell = find
          .ancestor(
            of: find.text('Pick'),
            matching: find.byType(DebugPanelShell),
          )
          .evaluate()
          .isNotEmpty;
      await tester.tap(find.text('Pick'));
      await tester.pumpAndSettle();

      // Assert
      expect(isInShell, isTrue);
      expect(await result, 'picked');
      expect(find.text('Pick'), findsNothing);
    });

    testWidgets('should draw a small rounded drag handle', (tester) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        const TestApp(home: Scaffold(body: DkBottomSheetDragHandle())),
      );

      // Assert
      final handle = find.descendant(
        of: find.byType(DkBottomSheetDragHandle),
        matching: find.byType(DecoratedBox),
      );
      final decoration =
          tester.widget<DecoratedBox>(handle).decoration as BoxDecoration;
      expect(tester.getSize(handle), const Size(36, 4));
      expect(decoration.borderRadius, DkRadius.full);
    });
  });

  group('DkToast', () {
    Future<BuildContext> pumpApp(WidgetTester tester) async {
      await tester.pumpWidget(const TestApp(home: Scaffold(body: Text('app'))));
      return tester.element(find.text('app'));
    }

    Color? snackBarColor(WidgetTester tester) =>
        tester.widget<SnackBar>(find.byType(SnackBar)).backgroundColor;

    testWidgets('should show each kind of message in its color', (
      tester,
    ) async {
      // Arrange
      final context = await pumpApp(tester);
      final kinds = {
        DkColors.success: () => DkToast.showSuccess(context, 'Saved'),
        DkColors.error: () => DkToast.showError(context, 'Saved'),
        DkColors.info: () => DkToast.showInfo(context, 'Saved'),
      };

      for (final MapEntry(key: color, value: show) in kinds.entries) {
        // Act
        show();
        await tester.pumpAndSettle();

        // Assert
        expect(find.text('Saved'), findsOneWidget);
        expect(snackBarColor(tester), color);
      }
    });

    testWidgets('should replace the message on screen', (tester) async {
      // Arrange
      final context = await pumpApp(tester);
      DkToast.showInfo(context, 'first');
      await tester.pumpAndSettle();

      // Act
      DkToast.showError(context, 'second');
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('first'), findsNothing);
      expect(find.text('second'), findsOneWidget);
    });

    testWidgets('should do nothing without a scaffold messenger', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Text('bare'),
        ),
      );
      final context = tester.element(find.text('bare'));

      // Act
      DkToast.showSuccess(context, 'Saved');
      await tester.pump();

      // Assert
      expect(tester.takeException(), isNull);
      expect(find.text('Saved'), findsNothing);
    });
  });
}
