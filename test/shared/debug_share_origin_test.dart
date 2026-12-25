import 'package:devscope/src/shared/debug_share_origin.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugShareOriginOf gives the tapped button rect', () {
    testWidgets('should give the widget rect on the screen', (tester) async {
      // Arrange
      final buttonKey = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              Positioned(
                left: 40,
                top: 100,
                width: 48,
                height: 24,
                child: SizedBox(key: buttonKey),
              ),
            ],
          ),
        ),
      );

      // Act
      final origin = debugShareOriginOf(buttonKey.currentContext);

      // Assert
      expect(origin, const Rect.fromLTWH(40, 100, 48, 24));
    });

    test('should give null without a context', () {
      // Arrange

      // Act
      final origin = debugShareOriginOf(null);

      // Assert
      expect(origin, isNull);
    });
  });
}
