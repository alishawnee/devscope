import 'package:devscope/src/flags/debug_feature_flags.dart';
import 'package:devscope/src/flags/widgets/debug_feature_flag_tile.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';

void main() {
  const flag = DebugFeatureFlag(
    key: 'statements.pdf',
    title: 'Statement PDF',
    description: 'Download statements as PDF',
    defaultValue: false,
  );
  late DebugFeatureFlags featureFlags;

  setUp(() => featureFlags = DebugFeatureFlags()..register([flag]));

  Future<void> pumpTile(
    WidgetTester tester, {
    DebugFeatureFlag shownFlag = flag,
  }) async {
    await tester.pumpWidget(
      TestApp(
        home: Scaffold(
          body: ListenableBuilder(
            listenable: featureFlags,
            builder: (context, _) => DebugFeatureFlagTile(
              flag: shownFlag,
              featureFlags: featureFlags,
            ),
          ),
        ),
      ),
    );
  }

  group('DebugFeatureFlagTile', () {
    testWidgets('should show the flag with its default source', (tester) async {
      // Arrange

      // Act
      await pumpTile(tester);

      // Assert
      expect(find.text('Statement PDF'), findsOneWidget);
      expect(find.text('Download statements as PDF'), findsOneWidget);
      expect(find.text('statements.pdf · Default'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(find.byIcon(Icons.undo), findsNothing);
    });

    testWidgets('should leave out a missing description and use the default', (
      tester,
    ) async {
      // Arrange
      const flagWithoutDescription = DebugFeatureFlag(
        key: 'statements.pdf',
        title: 'Statement PDF',
        defaultValue: true,
      );
      featureFlags = DebugFeatureFlags()..register([flagWithoutDescription]);

      // Act
      await pumpTile(tester, shownFlag: flagWithoutDescription);

      // Assert
      expect(find.text('Download statements as PDF'), findsNothing);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    });

    testWidgets('should override the flag when the switch is flipped', (
      tester,
    ) async {
      // Arrange
      await pumpTile(tester);

      // Act
      await tester.tap(find.byType(Switch));
      await tester.pump();

      // Assert
      expect(featureFlags.resolve('statements.pdf'), (
        value: true,
        source: DebugFeatureFlagSource.override,
      ));
      expect(find.text('statements.pdf · Override'), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    });

    testWidgets('should drop the override with the undo button', (
      tester,
    ) async {
      // Arrange
      featureFlags.setOverride('statements.pdf', true);
      await pumpTile(tester);

      // Act
      await tester.tap(find.byTooltip('Drop the override of Statement PDF'));
      await tester.pump();

      // Assert
      expect(featureFlags.overrideRows(), isEmpty);
      expect(find.text('statements.pdf · Default'), findsOneWidget);
      expect(find.byIcon(Icons.undo), findsNothing);
    });
  });
}
