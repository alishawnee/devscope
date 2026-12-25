import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_cut_text_layer.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const outline = ValueKey('debug-cut-text');
  const longText = 'A text much longer than the room it is given here';
  const cutText = SizedBox(
    width: 100,
    child: Text(longText, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

  tearDown(DebugPanelState.reset);

  Widget app(Widget body) => MaterialApp(
    builder: (context, child) => DebugCutTextLayer(child: child!),
    home: Scaffold(body: body),
  );

  Future<void> waitForAudit(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  group('DebugCutTextLayer outlines the texts that do not show whole', () {
    testWidgets('should outline the cut text and not the whole one', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        app(const Column(children: [Text('Whole'), cutText])),
      );

      // Act
      await waitForAudit(tester);

      // Assert
      expect(find.byKey(outline), findsOneWidget);
      expect(
        tester.getRect(find.byKey(outline)),
        tester.getRect(find.text(longText)),
      );
      expect(find.text('1 text is cut off'), findsOneWidget);
    });

    testWidgets('should drop the outline once the text has room', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(app(const Center(child: cutText)));
      await waitForAudit(tester);
      expect(find.byKey(outline), findsOneWidget);

      // Act
      await tester.pumpWidget(app(const Center(child: Text(longText))));
      await waitForAudit(tester);

      // Assert
      expect(find.byKey(outline), findsNothing);
      expect(find.text('No text is cut off here'), findsOneWidget);
    });

    testWidgets('should show nothing while the panel is open', (tester) async {
      // Arrange
      await tester.pumpWidget(app(const Center(child: cutText)));
      await waitForAudit(tester);

      // Act
      DebugPanelState.isOpen.value = true;
      await waitForAudit(tester);

      // Assert
      expect(find.byKey(outline), findsNothing);
      expect(find.textContaining('cut off'), findsNothing);
    });
  });

  group('findDebugCutTexts reads the laid out texts', () {
    Future<List<Rect>> audit(WidgetTester tester, Widget body) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: body)));
      return findDebugCutTexts(
        tester.renderObject<RenderBox>(find.byType(Scaffold)),
      );
    }

    testWidgets('should find a text cut without an ellipsis', (tester) async {
      // Act
      final found = await audit(
        tester,
        const Center(
          child: SizedBox(width: 100, height: 20, child: Text(longText)),
        ),
      );

      // Assert
      expect(found, [tester.getRect(find.text(longText))]);
    });

    testWidgets('should find a text that runs out of its row', (tester) async {
      // Act
      final found = await audit(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 100, child: Row(children: [Text(longText)])),
        ),
      );

      // Assert
      expect(tester.takeException(), isFlutterError);
      expect(found, hasLength(1));
    });

    testWidgets('should find a text that runs off a stack', (tester) async {
      // Act
      final found = await audit(
        tester,
        const Stack(
          children: [Positioned(left: 700, top: 10, child: Text(longText))],
        ),
      );

      // Assert
      expect(found, hasLength(1));
      expect(found.single.right, 800);
    });

    testWidgets('should find a text hidden from screen readers', (
      tester,
    ) async {
      // Act
      final found = await audit(
        tester,
        Center(
          child: Semantics(
            label: 'Read this instead',
            excludeSemantics: true,
            child: const ExcludeSemantics(child: cutText),
          ),
        ),
      );

      // Assert
      expect(found, hasLength(1));
    });

    testWidgets('should leave out what is not on screen', (tester) async {
      // Act
      final found = await audit(
        tester,
        const Column(
          children: [
            Offstage(child: cutText),
            Opacity(opacity: 0, child: cutText),
            IndexedStack(children: [Text('Shown'), cutText]),
          ],
        ),
      );

      // Assert
      expect(found, isEmpty);
    });

    testWidgets('should leave out the page below', (tester) async {
      // Arrange
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: cutText)));

      // Act
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (context) => const Scaffold(body: Text('Above')),
            ),
          )
          .ignore();
      await tester.pumpAndSettle();
      final found = findDebugCutTexts(
        tester.renderObject<RenderBox>(find.byType(Navigator)),
      );

      // Assert
      expect(found, isEmpty);
    });

    testWidgets('should leave out a badge sticking out of its row', (
      tester,
    ) async {
      // Act
      final found = await audit(
        tester,
        const Center(
          child: Row(
            children: [
              Badge(label: Text('12'), child: Icon(Icons.notifications)),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(width: 24, height: 24),
                  Positioned(top: -12, right: -8, child: Text('3')),
                ],
              ),
            ],
          ),
        ),
      );

      // Assert
      expect(found, isEmpty);
    });

    testWidgets('should look at the open dialog, not at the page behind', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: cutText)));

      // Act
      showDialog<void>(
        context: tester.element(find.byType(Scaffold)),
        builder: (context) => const Dialog(
          child: SizedBox(
            width: 90,
            child: Text(
              'In the dialog, too long as well',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ).ignore();
      await tester.pumpAndSettle();
      final found = findDebugCutTexts(
        tester.renderObject<RenderBox>(find.byType(Navigator)),
      );

      // Assert
      expect(found, [tester.getRect(find.textContaining('In the dialog'))]);
    });

    testWidgets('should keep the texts around a page inside a shell', (
      tester,
    ) async {
      // Act
      final found = await audit(
        tester,
        Column(
          children: [
            cutText,
            Expanded(
              child: Navigator(
                onGenerateRoute: (settings) => MaterialPageRoute<void>(
                  builder: (context) => const Text('Page'),
                ),
              ),
            ),
          ],
        ),
      );

      // Assert
      expect(found, hasLength(1));
    });

    testWidgets('should leave out icons, badges and moved texts', (
      tester,
    ) async {
      // Act
      final found = await audit(
        tester,
        Column(
          children: [
            const SizedBox(width: 10, height: 10, child: Icon(Icons.home)),
            const SizedBox(
              width: 100,
              height: 100,
              child: Stack(
                clipBehavior: Clip.none,
                children: [Positioned(top: -8, right: -8, child: Text('3'))],
              ),
            ),
            SizedBox(
              width: 100,
              child: Row(
                children: [
                  Transform.translate(
                    offset: const Offset(-30, 0),
                    child: const Text('Moved'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

      // Assert
      expect(found, isEmpty);
    });

    testWidgets('should leave out rows scrolled partly out of view', (
      tester,
    ) async {
      // Act
      final found = await audit(
        tester,
        Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: ScrollController(initialScrollOffset: 7),
                itemCount: 60,
                itemBuilder: (context, index) => Text('Item $index'),
              ),
            ),
          ],
        ),
      );

      // Assert
      expect(found, isEmpty);
    });
  });
}
