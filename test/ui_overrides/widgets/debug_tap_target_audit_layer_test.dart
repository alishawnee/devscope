import 'package:devscope/src/ui_overrides/widgets/debug_tap_target_audit_layer.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const smallTarget = ValueKey('small');
  const largeTarget = ValueKey('large');
  const outline = ValueKey('debug-small-tap-target');

  Widget target(Key key, double left, double size) => Positioned(
    left: left,
    top: 100,
    child: GestureDetector(
      key: key,
      onTap: () {},
      child: SizedBox(width: size, height: size),
    ),
  );

  Widget screen(List<Widget> targets) => MaterialApp(
    builder: (context, child) => DebugTapTargetAuditLayer(child: child!),
    home: Scaffold(body: Stack(children: targets)),
  );

  Future<void> waitForAudit(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  group('DebugTapTargetAuditLayer outlines small tap targets', () {
    testWidgets('should flag the small button and not the large one', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        screen([target(smallTarget, 20, 20), target(largeTarget, 200, 60)]),
      );

      // Act
      await waitForAudit(tester);

      // Assert
      expect(find.byKey(outline), findsOneWidget);
      expect(
        tester.getRect(find.byKey(outline)),
        tester.getRect(find.byKey(smallTarget)),
      );
      expect(find.text('1 tap target is smaller than 48 × 48'), findsOneWidget);
    });

    testWidgets('should count several small targets in the plural', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        screen([
          target(const ValueKey('first'), 20, 20),
          target(const ValueKey('second'), 200, 30),
        ]),
      );

      // Act
      await waitForAudit(tester);

      // Assert
      expect(find.byKey(outline), findsNWidgets(2));
      expect(
        find.text('2 tap targets are smaller than 48 × 48'),
        findsOneWidget,
      );
    });

    testWidgets('should flag a target exactly 48 by 48 as big enough', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(screen([target(largeTarget, 20, 48)]));

      // Act
      await waitForAudit(tester);

      // Assert
      expect(find.byKey(outline), findsNothing);
      expect(find.text('Every tap target is at least 48 × 48'), findsOneWidget);
    });

    testWidgets('should drop the outline once the small target is gone', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(screen([target(smallTarget, 20, 20)]));
      await waitForAudit(tester);
      expect(find.byKey(outline), findsOneWidget);

      // Act
      await tester.pumpWidget(screen([target(largeTarget, 20, 60)]));
      await waitForAudit(tester);

      // Assert
      expect(find.byKey(outline), findsNothing);
    });
  });

  group('findDebugSmallTapTargets reads the semantics tree', () {
    testWidgets('should return the rectangle of each small target', (
      tester,
    ) async {
      // Arrange
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                target(smallTarget, 20, 20),
                target(largeTarget, 200, 60),
              ],
            ),
          ),
        ),
      );

      // Act
      final view = tester.view;
      final found = findDebugSmallTapTargets(
        viewId: view.viewId,
        devicePixelRatio: view.devicePixelRatio,
      );

      // Assert
      semantics.dispose();
      expect(found, [tester.getRect(find.byKey(smallTarget))]);
    });

    Future<List<Rect>> auditList(
      WidgetTester tester, {
      required double itemHeight,
      double offset = 0,
    }) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView.builder(
              controller: ScrollController(initialScrollOffset: offset),
              itemExtent: itemHeight,
              itemCount: 60,
              itemBuilder: (context, index) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: Text('Item $index'),
              ),
            ),
          ),
        ),
      );
      final found = findDebugSmallTapTargets(
        viewId: tester.view.viewId,
        devicePixelRatio: tester.view.devicePixelRatio,
      );
      semantics.dispose();
      return found;
    }

    testWidgets('should leave out rows scrolled halfway out of view', (
      tester,
    ) async {
      // Act
      final found = await auditList(tester, itemHeight: 60, offset: 40);

      // Assert
      expect(found, isEmpty);
    });

    testWidgets('should still flag low rows inside a list', (tester) async {
      // Act
      final found = await auditList(tester, itemHeight: 30);

      // Assert
      expect(found, isNotEmpty);
      expect(found.every((rect) => rect.height == 30), isTrue);
    });

    testWidgets('should use the given minimum size', (tester) async {
      // Arrange
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Stack(children: [target(smallTarget, 20, 20)])),
        ),
      );

      // Act
      final found = findDebugSmallTapTargets(
        viewId: tester.view.viewId,
        devicePixelRatio: tester.view.devicePixelRatio,
        minimumSize: 16,
      );

      // Assert
      semantics.dispose();
      expect(found, isEmpty);
    });

    testWidgets('should return nothing for an unknown view', (tester) async {
      // Arrange
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: Stack(children: [target(smallTarget, 20, 20)])),
        ),
      );

      // Act
      final found = findDebugSmallTapTargets(
        viewId: tester.view.viewId + 1000,
        devicePixelRatio: tester.view.devicePixelRatio,
      );

      // Assert
      semantics.dispose();
      expect(found, isEmpty);
    });
  });
}
