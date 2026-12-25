import 'package:devscope/src/deep_links/debug_test_notification.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseDebugNotificationData reads the typed payload', () {
    test('should give every value as text, as Firebase does', () {
      // Act
      final data = parseDebugNotificationData(
        '{"link": "/orders/5", "count": 2, "order": {"id": 5}, "none": null}',
      );

      // Assert
      expect(data, {
        'link': '/orders/5',
        'count': '2',
        'order': '{"id":5}',
        'none': 'null',
      });
    });

    test('should give an empty payload for an empty text', () {
      expect(parseDebugNotificationData(' \n'), isEmpty);
    });

    test('should read the curly quotes an iPhone types', () {
      expect(parseDebugNotificationData('{“link”: “/orders/5”}'), {
        'link': '/orders/5',
      });
    });

    test('should keep curly quotes inside a right payload', () {
      expect(parseDebugNotificationData('{"text": "say “hi”"}'), {
        'text': 'say “hi”',
      });
    });

    for (final text in ['link', '[1]', '"text"', 'null', '{"link": }']) {
      test('should refuse $text', () {
        expect(
          () => parseDebugNotificationData(text),
          throwsA(isA<FormatException>()),
        );
      });
    }
  });
}
