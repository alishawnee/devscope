import 'package:devscope/src/ui_overrides/widgets/debug_widget_inspector_layer.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const box = ValueKey('box');
  const outline = ValueKey('debug-inspected-widget-outline');
  late int appTapCount;
  late int exitCount;

  setUp(() {
    appTapCount = 0;
    exitCount = 0;
  });

  Future<void> pumpLayer(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      builder: (context, child) =>
          DebugWidgetInspectorLayer(onExit: () => exitCount++, child: child!),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 40, top: 60),
            child: GestureDetector(
              key: box,
              onTap: () => appTapCount++,
              child: const SizedBox(
                width: 120,
                height: 40,
                child: ColoredBox(color: Colors.blue),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  group('DebugWidgetInspectorLayer inspects the tapped widget', () {
    testWidgets('should ask for a tap before anything is inspected', (
      tester,
    ) async {
      // Arrange

      // Act
      await pumpLayer(tester);

      // Assert
      expect(find.text('Tap a widget to inspect it'), findsOneWidget);
      expect(find.byKey(outline), findsNothing);
    });

    testWidgets('should outline and name the widget without tapping it', (
      tester,
    ) async {
      // Arrange
      await pumpLayer(tester);

      // Act
      await tester.tapAt(tester.getCenter(find.byKey(box)));
      await tester.pump();

      // Assert
      expect(appTapCount, 0);
      expect(find.text('Tap a widget to inspect it'), findsNothing);
      expect(find.text('ColoredBox'), findsOneWidget);
      expect(find.textContaining('ColoredBox ‹ SizedBox'), findsOneWidget);
      expect(find.textContaining('120.0 × 40.0'), findsOneWidget);
      expect(
        tester.getRect(find.byKey(outline)),
        tester.getRect(find.byKey(box)),
      );
    });

    testWidgets('should move the outline to the next tapped widget', (
      tester,
    ) async {
      // Arrange
      await pumpLayer(tester);
      await tester.tapAt(tester.getCenter(find.byKey(box)));
      await tester.pump();

      // Act
      await tester.tapAt(const Offset(700, 300));
      await tester.pump();

      // Assert
      expect(
        tester.getRect(find.byKey(outline)),
        isNot(tester.getRect(find.byKey(box))),
      );
      expect(find.textContaining('120.0 × 40.0'), findsNothing);
    });

    testWidgets('should call onExit when Exit is tapped', (tester) async {
      // Arrange
      await pumpLayer(tester);

      // Act
      await tester.tap(find.text('Exit'));
      await tester.pump();

      // Assert
      expect(exitCount, 1);
      expect(find.byKey(outline), findsNothing);
    });
  });
}
