import 'package:devscope/src/home/widgets/debug_tool_grid_section.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  Future<void> pumpSection(
    WidgetTester tester, {
    required double width,
    int tileCount = 9,
  }) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: DebugToolGridSection(
                  title: 'Inspect',
                  tiles: [
                    for (var index = 0; index < tileCount; index++)
                      ColoredBox(key: ValueKey(index), color: DkColors.info),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  int columnCount(WidgetTester tester) =>
      (tester.widget<GridView>(find.byType(GridView)).gridDelegate
              as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount;

  group('DebugToolGridSection', () {
    testWidgets('should show the title in capitals above every tile', (
      tester,
    ) async {
      // Arrange

      // Act
      await pumpSection(tester, width: 360, tileCount: 4);

      // Assert
      expect(find.text('INSPECT'), findsOneWidget);
      for (var index = 0; index < 4; index++) {
        expect(find.byKey(ValueKey(index)), findsOneWidget);
      }
    });

    testWidgets('should show nothing when it has no tiles', (tester) async {
      // Arrange

      // Act
      await pumpSection(tester, width: 360, tileCount: 0);

      // Assert
      expect(find.text('INSPECT'), findsNothing);
      expect(find.byType(GridView), findsNothing);
    });

    testWidgets('should keep three columns on a narrow phone', (tester) async {
      // Arrange

      // Act
      await pumpSection(tester, width: 280);

      // Assert
      expect(columnCount(tester), DebugToolGridSection.minimumColumnCount);
    });

    testWidgets('should add a column for each tile width that fits', (
      tester,
    ) async {
      // Arrange

      // Act
      await pumpSection(tester, width: 560);

      // Assert
      expect(columnCount(tester), 5);
    });

    testWidgets('should stop at eight columns on a wide screen', (
      tester,
    ) async {
      // Arrange
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // Act
      await pumpSection(tester, width: 1500);

      // Assert
      expect(columnCount(tester), 8);
    });
  });

  group('DebugModuleGroupLook', () {
    test('should give each group its accent color', () {
      // Arrange

      // Act
      final colors = {
        for (final group in DebugModuleGroup.values) group: group.accentColor,
      };

      // Assert
      expect(colors, {
        DebugModuleGroup.inspect: DkColors.toolBlue,
        DebugModuleGroup.simulate: DkColors.toolAmber,
        DebugModuleGroup.screens: DkColors.toolTeal,
      });
    });
  });
}
