import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('a debug chip stays readable when selected', () {
    testWidgets('should draw a selected chip with black text on the accent', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        MaterialApp(
          theme: DkTheme.panel(),
          home: const Scaffold(
            body: DkChip(label: 'staging', selected: true, onTap: _ignore),
          ),
        ),
      );

      // Assert
      final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip));
      expect(chip.selectedColor, DkColors.accent);
      expect(chip.labelStyle?.color, DkColors.black);
    });

    testWidgets('should draw an unselected chip with light text', (
      tester,
    ) async {
      // Arrange

      // Act
      await tester.pumpWidget(
        MaterialApp(
          theme: DkTheme.panel(),
          home: const Scaffold(
            body: DkChip(label: 'dev', onTap: _ignore),
          ),
        ),
      );

      // Assert
      final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip));
      expect(chip.labelStyle?.color, DkColors.gray100);
    });
  });
}

void _ignore() {}
