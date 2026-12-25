import 'package:devscope/devscope.dart';
import 'package:devscope/src/home/widgets/debug_tool_tile.dart';
import 'package:devscope/src/modules/built_in_debug_modules.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../utils/test_app.dart';

void main() {
  Future<void> pumpTile(WidgetTester tester, DebugToolTile tile) async {
    await tester.pumpWidget(
      TestApp(
        home: Center(child: SizedBox.square(dimension: 120, child: tile)),
      ),
    );
  }

  group('DebugToolTile shows a tool and reports taps', () {
    testWidgets('should report a tap', (tester) async {
      // Arrange
      var tapCount = 0;
      await pumpTile(
        tester,
        DebugToolTile(
          icon: Icons.bolt,
          label: 'Network chaos',
          onTap: () => tapCount++,
        ),
      );

      // Act
      await tester.tap(find.text('Network chaos'));

      // Assert
      expect(tapCount, 1);
    });

    testWidgets('should open from a screen reader', (tester) async {
      // Arrange
      final semantics = tester.ensureSemantics();
      var tapCount = 0;
      await pumpTile(
        tester,
        DebugToolTile(
          icon: Icons.bolt,
          label: 'Network chaos',
          onTap: () => tapCount++,
        ),
      );

      // Act
      tester.semantics.tap(find.semantics.byLabel('Network chaos'));
      await tester.pump();

      // Assert
      expect(tapCount, 1);
      semantics.dispose();
    });

    testWidgets('should show its live status', (tester) async {
      // Arrange

      // Act
      await pumpTile(
        tester,
        DebugToolTile(
          icon: Icons.bolt,
          label: 'Network chaos',
          statusLabel: 'On',
          onTap: () {},
        ),
      );

      // Assert
      expect(find.text('On'), findsOneWidget);
    });

    testWidgets('should spin and ignore taps while its action runs', (
      tester,
    ) async {
      // Arrange
      var tapCount = 0;
      await pumpTile(
        tester,
        DebugToolTile(
          icon: Icons.logout,
          label: 'Log out',
          isBusy: true,
          onTap: () => tapCount++,
        ),
      );

      // Act
      await tester.tap(find.text('Log out'));

      // Assert
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tapCount, 0);
    });
  });

  group('the tile centers its icon and label', () {
    for (final label in ['Logs', 'UI and accessibility']) {
      testWidgets('should center "$label"', (tester) async {
        // Arrange

        // Act
        await pumpTile(
          tester,
          DebugToolTile(icon: Icons.bolt, label: label, onTap: () {}),
        );

        // Assert
        final center = tester.getCenter(find.byType(DebugToolTile)).dx;
        final badge = find.byKey(const ValueKey('debug-tool-icon-badge'));
        expect(tester.getCenter(badge).dx, moreOrLessEquals(center));
        expect(tester.getCenter(find.text(label)).dx, moreOrLessEquals(center));
      });
    }
  });

  group('the tile colors its icon with its tool color', () {
    testWidgets('should tint the icon and its square with the accent color', (
      tester,
    ) async {
      // Arrange

      // Act
      await pumpTile(
        tester,
        DebugToolTile(
          icon: Icons.swap_vert,
          label: 'Network',
          accentColor: DkColors.toolBlue,
          onTap: () {},
        ),
      );

      // Assert
      final icon = tester.widget<Icon>(find.byIcon(Icons.swap_vert));
      expect(icon.color, DkColors.toolBlue);
      final badge = tester.widget<Container>(
        find.byKey(const ValueKey('debug-tool-icon-badge')),
      );
      expect(
        (badge.decoration! as BoxDecoration).color,
        DkColors.toolBlue.withValues(alpha: 0.16),
      );
    });

    test('should pick dark text on a light status color', () {
      // Arrange

      // Act
      final textOnAmber = DkColors.onColor(DkColors.toolAmber);
      final textOnIndigo = DkColors.onColor(DkColors.toolIndigo);

      // Assert
      expect(textOnAmber, DkColors.gray900);
      expect(textOnIndigo, DkColors.white);
    });
  });

  group('every built-in tool has a color of its own', () {
    test('should give no two built-in tools the same color', () {
      // Arrange

      // Act
      final colors = [
        for (final module in builtInDebugModules()) module.accentColor,
      ];

      // Assert
      expect(colors, everyElement(isNotNull));
      expect(colors.toSet(), hasLength(colors.length));
    });
  });
}
