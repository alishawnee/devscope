import 'package:devscope/devscope.dart';
import 'package:devscope/src/flags/debug_feature_flags_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DebugFeatureFlags featureFlags;
  bool? remoteValue;

  setUp(() {
    remoteValue = null;
    featureFlags = DebugFeatureFlags()
      ..register([
        DebugFeatureFlag(
          key: 'statements.pdf',
          title: 'Statement PDF',
          defaultValue: false,
          readRemoteValue: () => remoteValue,
        ),
      ]);
  });

  group('a flag resolves to the override, then remote, then default', () {
    test('should use the default with no override and no remote value', () {
      // Arrange

      // Act
      final resolved = featureFlags.resolve('statements.pdf');

      // Assert
      expect(resolved, (
        value: false,
        source: DebugFeatureFlagSource.defaultValue,
      ));
    });

    test('should prefer the remote value over the default', () {
      // Arrange
      remoteValue = true;

      // Act
      final resolved = featureFlags.resolve('statements.pdf');

      // Assert
      expect(resolved, (value: true, source: DebugFeatureFlagSource.remote));
    });

    test('should use the default when reading the remote value throws', () {
      // Arrange
      featureFlags.register([
        DebugFeatureFlag(
          key: 'checkout.new',
          title: 'New checkout',
          defaultValue: true,
          readRemoteValue: () => throw StateError('not ready'),
        ),
      ]);

      // Act
      final resolved = featureFlags.resolve('checkout.new');

      // Assert
      expect(resolved, (
        value: true,
        source: DebugFeatureFlagSource.defaultValue,
      ));
    });

    test('should prefer an override over the remote value', () {
      // Arrange
      remoteValue = true;

      // Act
      featureFlags.setOverride('statements.pdf', false);

      // Assert
      expect(featureFlags.resolve('statements.pdf'), (
        value: false,
        source: DebugFeatureFlagSource.override,
      ));
    });

    test('should go back to the default when the override is dropped', () {
      // Arrange
      featureFlags.setOverride('statements.pdf', true);

      // Act
      featureFlags.clearOverride('statements.pdf');

      // Assert
      expect(featureFlags.isEnabled('statements.pdf'), isFalse);
    });

    test('should refuse an override of a flag never registered', () {
      // Arrange

      // Act
      void overrideUnknownFlag() =>
          featureFlags.setOverride('unknown.flag', true);

      // Assert
      expect(overrideUnknownFlag, throwsArgumentError);
      expect(featureFlags.hasOverrides, isFalse);
    });
  });

  group('the feature flags screen overrides a flag', () {
    testWidgets('should override a flag when its switch is tapped', (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(home: DebugFeatureFlagsScreen(featureFlags: featureFlags)),
      );

      // Act
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      // Assert
      expect(featureFlags.resolve('statements.pdf'), (
        value: true,
        source: DebugFeatureFlagSource.override,
      ));
      expect(find.text('statements.pdf · Override'), findsOneWidget);
    });
  });
}
