import 'package:devscope/src/ui/dk_tokens.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  group('DebugSectionCard', () {
    testWidgets('should show its icon, title, action and content', (
      tester,
    ) async {
      // Arrange
      var tapCount = 0;

      // Act
      await tester.pumpWidget(
        TestApp(
          home: Scaffold(
            body: DebugSectionCard(
              title: 'Headers',
              icon: Icons.list,
              iconColor: DkColors.toolBlue,
              trailing: IconButton(
                icon: const Icon(Icons.copy),
                onPressed: () => tapCount++,
              ),
              child: const Text('content'),
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.copy));

      // Assert
      expect(find.text('Headers'), findsOneWidget);
      expect(find.text('content'), findsOneWidget);
      expect(
        tester.widget<Icon>(find.byIcon(Icons.list)).color,
        DkColors.toolBlue,
      );
      expect(tapCount, 1);
      expect(
        tester.getTopLeft(find.text('content')).dy,
        greaterThan(tester.getBottomLeft(find.text('Headers')).dy),
      );
    });

    testWidgets('should cut a long title instead of overflowing', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        TestApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              child: DebugSectionCard(
                title: 'A ' * 80,
                icon: Icons.list,
                iconColor: DkColors.toolBlue,
                child: const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      );

      // Assert
      expect(tester.takeException(), isNull);
    });
  });
}
