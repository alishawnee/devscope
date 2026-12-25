import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A wrapping row of chips, one selected, for the debug panel's settings
/// and filters.
class DebugChoiceChips<T> extends StatelessWidget {
  const DebugChoiceChips({
    super.key,
    required this.choices,
    required this.selectedChoice,
    required this.labelOf,
    required this.onSelected,
  });

  final List<T> choices;
  final T selectedChoice;
  final String Function(T choice) labelOf;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: DkSpacing.space2,
      runSpacing: DkSpacing.space2,
      children: [
        for (final choice in choices)
          DkChip(
            label: labelOf(choice),
            size: DkChipSize.small,
            selected: choice == selectedChoice,
            onTap: () => onSelected(choice),
          ),
      ],
    );
  }
}
