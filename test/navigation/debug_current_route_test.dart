import 'package:devscope/src/navigation/debug_current_route.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DebugCurrentRoute.reset);

  group('the current route keeps the last known app screen', () {
    test('should keep a remembered screen', () {
      // Arrange

      // Act
      DebugCurrentRoute.remember('/checkout');

      // Assert
      expect(DebugCurrentRoute.location, '/checkout');
    });

    test('should not replace a known screen with an unknown one', () {
      // Arrange
      DebugCurrentRoute.remember('/checkout');

      // Act
      DebugCurrentRoute.remember(null);

      // Assert
      expect(DebugCurrentRoute.location, '/checkout');
    });

    test('should forget the screen on reset', () {
      // Arrange
      DebugCurrentRoute.remember('/checkout');

      // Act
      DebugCurrentRoute.reset();

      // Assert
      expect(DebugCurrentRoute.location, isNull);
    });
  });
}
