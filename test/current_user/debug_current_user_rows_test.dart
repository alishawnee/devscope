import 'package:devscope/src/current_user/debug_current_user_rows.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugCurrentUserRows shows the fields the app gave', () {
    test('should keep plain fields and mask the others', () {
      // Arrange
      final user = {
        'userId': 48213,
        'accountType': 'merchant',
        'phone': '07701234567',
        'token': 'abc123',
        'isVerified': true,
      };

      // Act
      final rows = debugCurrentUserRows(user);

      // Assert
      expect(rows, {
        'userId': '48213',
        'accountType': 'merchant',
        'phone': '****4567',
        'token': '(redacted)',
        'isVerified': 'true',
      });
    });

    test('should show a nested field as JSON, masked', () {
      // Arrange
      final user = {
        'business': {'id': 7, 'pin': '4821'},
        'roles': ['owner', 'cashier'],
      };

      // Act
      final rows = debugCurrentUserRows(user);

      // Assert
      expect(rows, {
        'business': '{"id":7,"pin":"(redacted)"}',
        'roles': '["owner","cashier"]',
      });
    });

    test('should say so for an empty field', () {
      // Arrange

      // Act
      final rows = debugCurrentUserRows({'branch': null, 'note': ''});

      // Assert
      expect(rows, {'branch': '(none)', 'note': '(none)'});
    });
  });
}
