import 'dart:convert';
import 'dart:typed_data';

import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugHttpRedactor masks fields of other forms than plain JSON', () {
    const redactor = DebugHttpRedactor();

    for (final (body, expected) in _otherForms) {
      test('should give $expected', () {
        expect(redactor.redactBody(body), expected);
        // Masking again changes nothing.
        expect(redactor.redactBody(expected), expected);
      });
    }

    test('should mask flat nested, numbered and longer names in JSON', () {
      // Arrange
      final body = {
        'user.password': 'hunter2',
        'user[pin]': 'hunter2',
        'password2': 'hunter2',
        'new_password_confirmation': 'hunter2',
        'secret_access_key': 'hunter2',
        'authentication': 'biometric',
        'v1.2': 'readable',
        '2': 'readable',
      };

      // Act
      final masked = redactor.redactBody(body)! as Map<String, Object?>;

      // Assert
      expect(
        masked.values.where((value) => value == '(redacted)'),
        hasLength(5),
      );
      expect(masked['authentication'], 'biometric');
      expect(masked['v1.2'], 'readable');
      expect(masked['2'], 'readable');
    });

    test('should mask a value cut inside its closing tag', () {
      for (var offset = 9; offset < 70; offset++) {
        // Arrange
        final kept = SensitiveDataRedactor.keptPrefixChars - offset;
        final text =
            '${'x ' * (kept ~/ 2)}${kept.isOdd ? ' ' : ''}'
            '<n:password>hunter2 and more</n:password>'
            '${' z' * SensitiveDataRedactor.maxTextChars}';

        // Act
        final masked = '${redactor.redactBody(text)}';

        // Assert
        expect(masked, isNot(contains('hunter2')), reason: 'at $offset');
        expect(masked, isNot(contains('and more')), reason: 'at $offset');
      }
    });

    test('should mask many unclosed CDATA quickly', () {
      // Arrange
      final text = '${'<a><![CDATA[' * 20000}</';
      final watch = Stopwatch()..start();

      // Act
      redactor.redactBody(text);

      // Assert
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('should mask a nested query field and sign-in headers', () {
      // Act
      final url = redactor.redactUrl(
        Uri.https('api.example.com', '/x', {'user[pin]': '4321', 'a[b]': '1'}),
      );
      final headers = redactor.redactHeaders({
        'X-Signature': 'hunter2',
        'Authentication': 'hunter2',
        'Ocp-Apim-Subscription-Key': 'hunter2',
      });

      // Assert
      expect(url, isNot(contains('4321')));
      expect(url, contains('a%5Bb%5D=1'));
      expect(headers.values.toSet(), {'(redacted)'});
    });
  });

  const httpRedactor = DebugHttpRedactor();

  group('DebugHttpRedactor masks headers, URLs and bodies', () {
    test('should mask the authorization and cookie headers whole', () {
      // Arrange
      final headers = {
        'Authorization': 'Bearer token',
        'Cookie': 'session=1',
        'Accept': 'application/json',
      };

      // Act
      final redactedHeaders = httpRedactor.redactHeaders(headers);

      // Assert
      expect(redactedHeaders, {
        'Authorization': '(redacted)',
        'Cookie': '(redacted)',
        'Accept': 'application/json',
      });
    });

    test('should join a header with several values', () {
      // Arrange
      final headers = {
        'Accept': ['application/json', 'text/plain'],
      };

      // Act
      final redactedHeaders = httpRedactor.redactHeaders(headers);

      // Assert
      expect(redactedHeaders['Accept'], 'application/json, text/plain');
    });

    test('should keep the last four digits of a phone query parameter', () {
      // Arrange
      final uri = Uri.parse(
        'https://api.example.com/v1/lookup?phone=+9647701234567',
      );

      // Act
      final url = httpRedactor.redactUrl(uri);

      // Assert
      expect(url, contains('4567'));
      expect(url, isNot(contains('+9647701234567')));
    });

    test('should decode and mask a JSON string body', () {
      // Arrange
      const body = '{"pin": "1234", "name": "Shop"}';

      // Act
      final redactedBody = httpRedactor.redactBody(body);

      // Assert
      expect(redactedBody, {'pin': '(redacted)', 'name': 'Shop'});
    });

    test('should describe bytes that are not text by their size', () {
      // Arrange
      final body = Uint8List.fromList([0xff, 0xfe, 0x00, 0x01]);

      // Act
      final redactedBody = httpRedactor.redactBody(body);

      // Assert
      expect(redactedBody, '(binary, 4 bytes)');
    });

    test('should decode bytes that hold JSON', () {
      // Arrange
      final body = utf8.encode('{"name": "Shop"}');

      // Act
      final redactedBody = httpRedactor.redactBody(body);

      // Assert
      expect(redactedBody, {'name': 'Shop'});
    });

    test('should describe a missing body as empty', () {
      // Arrange

      // Act
      final description = httpRedactor.describeBody(
        httpRedactor.redactBody(null),
      );

      // Assert
      expect(description, '(empty)');
    });

    test('should describe a masked body as JSON one field per line', () {
      // Arrange
      final redactedBody = httpRedactor.redactBody({'name': 'Shop'});

      // Act
      final description = httpRedactor.describeBody(redactedBody);

      // Assert
      expect(description, '{\n  "name": "Shop"\n}');
    });
  });

  group('DebugHttpRedactor masks the URL path and credentials', () {
    test('should mask a card number in the path', () {
      // Arrange
      final uri = Uri.parse(
        'https://api.example.com/x/cards/4111111111111111/limits',
      );

      // Act
      final url = httpRedactor.redactUrl(uri);

      // Assert
      expect(url, 'https://api.example.com/x/cards/****1111/limits');
    });

    test('should mask a URL that is not UTF-8 instead of failing', () {
      // Arrange
      final uri = Uri.parse(
        'https://api.example.com/caf%E9/4111111111111111?q=%E9&token=abc',
      );

      // Act
      final url = httpRedactor.redactUrl(uri);

      // Assert
      expect(url, contains('/****1111?'));
      expect(url, isNot(contains('abc')));
    });

    test('should mask a phone number used as a query name', () {
      final uri = Uri.parse('https://api.example.com/x?%2B9647701234567=1');

      expect(httpRedactor.redactUrl(uri), isNot(contains('9647701234567')));
    });

    test('should mask a phone number in the path of a URL with a query', () {
      // Arrange
      final uri = Uri.parse(
        'https://api.example.com/customers/+9647701234567?token=abc',
      );

      // Act
      final url = httpRedactor.redactUrl(uri);

      // Assert
      expect(url, isNot(contains('9647701234567')));
      expect(url, isNot(contains('abc')));
    });

    for (final segment in [
      'f3Kq9ZpL0aXv2YtR7wBn4CsD',
      'reset_8hG2kL9qPzX4mN7vB1cR5tYw',
      'd41d8cd98f00b204e9800998ecf8427e',
      'eyJhbGciOiJIUzI1NiIsInR5cCI6',
      'eyJzdWIiOiJhYmNkZWZnaGlqIn',
      'ord12345678901234567890ab',
      'x7kq2mzv9wnpt4rb8sdl3hcf',
    ]) {
      test('should cut the opaque path token $segment to its tail', () {
        // Arrange
        final uri = Uri.parse('https://api.example.com/v1/reset/$segment');

        // Act
        final url = httpRedactor.redactUrl(uri);

        // Assert
        final tail = segment.substring(segment.length - 4);
        expect(url, 'https://api.example.com/v1/reset/****$tail');
      });
    }

    for (final segment in [
      'merchant-onboarding-profile',
      '1234567890123456789012345',
      'v1',
      'getUserTransactionHistoryV2',
      'flutter-3-44-release-notes-2026',
      'getAllNotificationPreferencesForUserV3',
      'order-2026-12-14-1234567890',
      // A UUID is an id, not a secret: kept readable on purpose.
      '3f2b8c9a-1d4e-4b6f-9a7c-2e5d8f0b1a3c',
    ]) {
      test('should keep the path segment $segment', () {
        // Arrange
        final uri = Uri.parse('https://api.example.com/x/$segment');

        // Act
        final url = httpRedactor.redactUrl(uri);

        // Assert
        expect(url, 'https://api.example.com/x/$segment');
      });
    }

    test('should replace user credentials whole', () {
      // Arrange
      final uri = Uri.parse('https://bob:hunter2@api.example.com/v1');

      // Act
      final url = httpRedactor.redactUrl(uri);

      // Assert
      expect(url, isNot(contains('hunter2')));
      expect(url, isNot(contains('bob')));
    });

    test('should leave a URL without secrets as it is', () {
      // Arrange
      final uri = Uri.parse('https://api.example.com/v1/profile/');

      // Act
      final url = httpRedactor.redactUrl(uri);

      // Assert
      expect(url, 'https://api.example.com/v1/profile/');
    });
  });

  group('DebugHttpRedactor keeps a list of numbers as JSON', () {
    test('should keep a JSON array of small integers', () {
      // Arrange
      final body = [101, 202];

      // Act
      final redactedBody = httpRedactor.redactBody(body);

      // Assert
      expect(redactedBody, [101, 202]);
    });
  });

  group('DebugHttpRedactor masks the URL fragment', () {
    test('should mask a token in the fragment', () {
      // Arrange
      final uri = Uri.parse(
        'https://auth.example.com/cb#access_token=abc123&expires_in=3600',
      );

      // Act
      final url = httpRedactor.redactUrl(uri);

      // Assert
      expect(url, isNot(contains('abc123')));
      expect(url, contains('expires_in=3600'));
    });
  });

  group('DebugHttpRedactor masks a request model by its JSON fields', () {
    test('should mask the secret field of a model sent as the body', () {
      // Arrange
      const httpRedactor = DebugHttpRedactor();
      const request = _PinRequest(pin: '4821', amount: 250);

      // Act
      final redactedBody = httpRedactor.redactBody(request);

      // Assert
      expect(redactedBody, {'pin': '(redacted)', 'amount': 250});
    });

    test('should keep a JSON string that looks like a number as text', () {
      // Assert
      expect(httpRedactor.redactBody('123'), '123');
      expect(httpRedactor.redactBody('true'), 'true');
      expect(httpRedactor.redactBody('4111111111111111'), '****1111');
      expect(httpRedactor.redactBody('{"a":1}'), {'a': 1});
      expect(httpRedactor.redactBody(utf8.encode('123')), 123);
    });

    test('should mask the session id in a path', () {
      // Act
      final url = httpRedactor.redactUrl(
        Uri.parse('https://h.io/a;jsessionid=ABCDEF123456?x=1'),
      );

      // Assert
      expect(url, isNot(contains('ABCDEF')));
      expect(url, endsWith('?x=1'));
    });
  });
}

/// Bodies whose secret, `hunter2`, sits in a field of another form than
/// plain JSON, and what stays readable.
const List<(String, String)> _otherForms = [
  ('user[password]=hunter2&a=1', 'user[password]=(redacted)&a=1'),
  ('user%5Bpassword%5D=hunter2&a=1', 'user%5Bpassword%5D=(redacted)&a=1'),
  ('pins[0][pin]=hunter2, b[x]=1', 'pins[0][pin]=(redacted), b[x]=1'),
  ('list[0]=hello', 'list[0]=hello'),
  (
    '<a><Password>hunter2</Password></a>',
    '<a><Password>(redacted)</Password></a>',
  ),
  ('<n:pin x="1">hunter2</n:pin>', '<n:pin x="1">(redacted)</n:pin>'),
  ('<pin><![CDATA[hunter2]]></pin>', '<pin>(redacted)</pin>'),
  ('<phone>07701234567</phone>', '<phone>****4567</phone>'),
  ('<note>pay <b>now</b></note>', '<note>pay <b>now</b></note>'),
];

class _PinRequest {
  const _PinRequest({required this.pin, required this.amount});

  final String pin;
  final int amount;

  Map<String, Object> toJson() => {'pin': pin, 'amount': amount};

  @override
  String toString() => 'PinRequest';
}
