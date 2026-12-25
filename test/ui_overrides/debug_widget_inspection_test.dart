import 'package:devscope/src/ui_overrides/debug_widget_inspection.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Excluded extends StatelessWidget {
  const _Excluded({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class TaggedBox extends StatelessWidget {
  const TaggedBox({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 50,
    height: 30,
    child: ColoredBox(color: Color(0xFF00FF00)),
  );
}

void main() {
  const rootKey = ValueKey('root');
  const originKey = ValueKey('origin');

  Future<void> pumpTree(WidgetTester tester, Widget child) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Align(
        alignment: Alignment.topLeft,
        child: Padding(
          key: originKey,
          padding: const EdgeInsets.only(left: 10, top: 20),
          child: SizedBox(
            key: rootKey,
            width: 300,
            height: 300,
            child: Align(alignment: Alignment.topLeft, child: child),
          ),
        ),
      ),
    ),
  );

  DebugWidgetInspection? inspectAt(
    WidgetTester tester,
    Offset globalPosition, {
    bool Function(Widget widget)? isExcluded,
  }) => inspectDebugWidgetAt(
    globalPosition,
    root: tester.renderObject<RenderBox>(find.byKey(rootKey)),
    origin: tester.renderObject<RenderBox>(find.byKey(originKey)),
    isExcluded: isExcluded,
  );

  group('inspectDebugWidgetAt finds the widget under a point', () {
    testWidgets('should give its size, position and render object', (
      tester,
    ) async {
      // Arrange
      await pumpTree(
        tester,
        const Padding(padding: EdgeInsets.all(8), child: TaggedBox()),
      );

      // Act
      final inspection = inspectAt(tester, const Offset(30, 40));

      // Assert
      expect(inspection, isNotNull);
      expect(inspection!.rect, const Rect.fromLTWH(18, 28, 50, 30));
      expect(inspection.details['Size'], '50.0 × 30.0');
      expect(inspection.details['Position'], '18.0, 28.0');
      expect(inspection.details['Render object'], '_RenderColoredBox');
      expect(inspection.details['Padding'], 'EdgeInsets.all(8.0)');
    });

    testWidgets('should list the widgets around it, innermost first', (
      tester,
    ) async {
      // Arrange
      await pumpTree(
        tester,
        const Padding(padding: EdgeInsets.all(8), child: TaggedBox()),
      );

      // Act
      final inspection = inspectAt(tester, const Offset(30, 40));

      // Assert
      expect(inspection!.widgetPath.take(4), [
        'ColoredBox',
        'SizedBox',
        'TaggedBox',
        'Padding',
      ]);
      expect(inspection.widgetPath.length, lessThanOrEqualTo(8));
      expect(
        inspection.widgetPath.where((name) => name.startsWith('_')),
        isEmpty,
      );
    });

    testWidgets('should describe the text style and the background', (
      tester,
    ) async {
      // Arrange
      await pumpTree(
        tester,
        Container(
          decoration: const BoxDecoration(
            color: Color(0xFF112233),
            borderRadius: BorderRadius.all(Radius.circular(6)),
          ),
          child: const Text(
            'Pay',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFFFF0000),
            ),
          ),
        ),
      );

      // Act
      final inspection = inspectAt(tester, tester.getCenter(find.text('Pay')));

      // Assert
      expect(inspection!.widgetPath.first, 'RichText');
      expect(
        inspection.details['Text style'],
        'size 14.0, FontWeight.w700, #FFFF0000',
      );
      expect(inspection.details['Background'], '#FF112233');
      expect(inspection.details['Corner radius'], contains('6.0'));
    });

    testWidgets('should skip what is built under an excluded widget', (
      tester,
    ) async {
      // Arrange
      await pumpTree(tester, const _Excluded(child: TaggedBox()));

      // Act
      final inspection = inspectAt(
        tester,
        const Offset(30, 40),
        isExcluded: (widget) => widget is _Excluded,
      );

      // Assert
      expect(inspection, isNotNull);
      expect(inspection!.widgetPath, isNot(contains('TaggedBox')));
      expect(inspection.rect, const Rect.fromLTWH(10, 20, 300, 300));
    });

    testWidgets('should find nothing outside the root', (tester) async {
      // Arrange
      await pumpTree(tester, const TaggedBox());

      // Act
      final inspection = inspectAt(tester, const Offset(500, 500));

      // Assert
      expect(inspection, isNull);
    });
  });
}
