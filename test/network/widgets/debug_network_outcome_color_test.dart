import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/widgets/debug_network_outcome_color.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugNetworkOutcomeColor', () {
    test('should give each outcome its color', () {
      // Arrange
      const expectedColors = {
        DebugNetworkCallOutcome.pending: DkColors.gray500,
        DebugNetworkCallOutcome.success: DkColors.success,
        DebugNetworkCallOutcome.clientError: DkColors.warning,
        DebugNetworkCallOutcome.serverError: DkColors.error,
        DebugNetworkCallOutcome.failed: DkColors.error,
      };

      // Act
      final colors = {
        for (final outcome in DebugNetworkCallOutcome.values)
          outcome: outcome.color,
      };

      // Assert
      expect(colors, expectedColors);
    });
  });
}
