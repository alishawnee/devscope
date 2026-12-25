import 'package:devscope/src/deep_links/debug_deep_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseDebugDeepLink reads links and in-app paths only', () {
    for (final (text, isLink) in [
      ('myapp://orders/5', true),
      (' https://example.com/orders/5?tab=items ', true),
      ('myapp:/orders', true),
      ('/orders/5', true),
      ('', false),
      ('orders', false),
      ('//example.com/orders', false),
      ('myapp://', false),
      ('myapp://orders 5', false),
      ('FLUTTER_NOTIFICATION_CLICK', false),
    ]) {
      test('should ${isLink ? 'accept' : 'refuse'} "$text"', () {
        // Arrange

        // Act
        final link = parseDebugDeepLink(text);

        // Assert
        expect(link?.toString(), isLink ? text.trim() : null);
      });
    }
  });

  group('debugDeepLinkIn finds the link of a payload', () {
    for (final (data, expected) in [
      ({'deep_link': 'myapp://orders/5', 'id': '5'}, 'myapp://orders/5'),
      ({'Link': '/orders/5'}, '/orders/5'),
      ({'url': 'https://a.example/x', 'deepLink': 'myapp://x'}, 'myapp://x'),
      ({'image_url': 'https://a.example/x.png'}, null),
      ({'link': 5, 'route': ''}, null),
      ({'click_action': 'FLUTTER_NOTIFICATION_CLICK'}, null),
      ({'click_action': 'myapp://orders/5'}, 'myapp://orders/5'),
      ({'action_url': 'myapp://orders/5'}, 'myapp://orders/5'),
      ({'link': Uri.parse('myapp://orders/5')}, 'myapp://orders/5'),
      (
        {
          'data': {'link': 'myapp://orders/5'},
        },
        'myapp://orders/5',
      ),
      ({'payload': '{"link":"myapp://orders/5"}'}, 'myapp://orders/5'),
      ({'payload': '{"link":'}, null),
    ]) {
      test('should find $expected in $data', () {
        // Arrange

        // Act
        final link = debugDeepLinkIn(data);

        // Assert
        expect(link?.toString(), expected);
      });
    }
  });

  group('maskDebugLinksIn masks the links of a payload', () {
    for (final (value, secret) in <(Object, String)>[
      ('myapp://ali:hunter2@orders/5', 'hunter2'),
      ('myapp://verify/abc123def456ghi789jkl012mno345', 'abc123def'),
      ('https://a.example/x?link=myapp%3A%2F%2Fy%3Ftoken%3Dabc123', 'abc123'),
      ('{"link":"myapp://ali:hunter2@orders/5"}', 'hunter2'),
      (
        [
          {'link': Uri.parse('myapp://ali:hunter2@orders/5')},
        ],
        'hunter2',
      ),
    ]) {
      test('should hide $secret in $value', () {
        // Arrange

        // Act
        final masked = maskDebugLinksIn({'value': value});

        // Assert
        expect('$masked', isNot(contains(secret)));
      });
    }

    test('should keep what holds no secret as it was sent', () {
      // Arrange
      final data = {
        'link': 'MyApp://Orders/طلب?tab=items',
        'payload': '{ "id": 5 }',
        'count': 3,
        'note': 'Hello',
      };

      // Act
      final masked = maskDebugLinksIn(data);

      // Assert
      expect(masked, data);
    });

    test('should not loop on a map that holds itself', () {
      // Arrange
      final data = <String, Object?>{};
      data['self'] = data;

      // Act
      final masked = maskDebugLinksIn(data);

      // Assert
      expect(masked, isA<Map<Object?, Object?>>());
    });
  });

  test('should mask the secrets of a shown link', () {
    // Arrange
    final link = Uri.parse('myapp://reset?token=abc123&step=2');

    // Act
    final shownLink = maskedDebugDeepLink(link);

    // Assert
    expect(shownLink, isNot(contains('abc123')));
    expect(shownLink, startsWith('myapp://reset?'));
    expect(shownLink, contains('step=2'));
  });
}
