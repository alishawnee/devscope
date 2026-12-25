import 'dart:convert';

import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const redactor = SensitiveDataRedactor.standard;

  group('SensitiveDataRedactor masks numbers however they are written', () {
    test('should mask data used as a field name, each field kept', () {
      // Act
      final masked = redactor.redactValue({
        '+9647701234567': 5,
        '+9647711234567': 6,
        'orderId': 7,
      });

      // Assert
      expect(masked, {'****4567': 5, '****4567 (2)': 6, 'orderId': 7});
    });

    for (final (text, masked) in [
      ('call +٩٦٤٧٧٠١٢٣٤٥٦٧ now', 'call ****4567 now'),
      ('card ٤١١١ ١١١١ ١١١١ ١١١١', 'card ****1111'),
      ('+۹۶۴۷۷۰۱۲۳۴۵۶۷', '****4567'),
      ('+1 (415) 555-2671', '****2671'),
      ('+964.770.123.4567', '****4567'),
      ('4111\u00a01111\u00a01111\u00a01111', '****1111'),
      ('x.io/?q=ali%40gmail.com&b=1', 'x.io/?q=****%40gmail.com&b=1'),
    ]) {
      test('should mask $text', () {
        expect(redactor.redactText(text), masked);
      });
    }

    for (final text in [
      'السعر ١٢٥٠٠٠٠ دينار في ٢٠٢٦',
      'balance +1250000.500',
      '+12.5 (3 of 4)',
      'icon@2x.png',
    ]) {
      test('should leave $text as it is', () {
        expect(redactor.redactText(text), text);
      });
    }

    test('should mask a local number typed with Arabic digits', () {
      // Arrange
      SensitiveDataRedactor.configureAppRules(
        phonePatterns: [SensitiveDataRedactor.iraqiMobilePattern],
      );
      addTearDown(SensitiveDataRedactor.resetAppRules);

      // Assert
      expect(redactor.redactText('٠٧٧٠١٢٣٤٥٦٧'), '****4567');
      expect(redactor.redactText('(0770) 123 4567'), '(****4567');
    });
  });

  test('redactValue should give numbers JSON cannot hold as text', () {
    // Arrange
    const redactor = SensitiveDataRedactor.standard;

    // Act
    final masked = redactor.redactValue({
      'rates': [double.nan, double.infinity, 1.5],
    });

    // Assert
    expect(masked, {
      'rates': ['NaN', 'Infinity', 1.5],
    });
  });

  group('redactValue masks secret fields whole', () {
    for (final secretKey in [
      'accessToken',
      'access_token',
      'Authorization',
      'otp',
      'pin',
      'password',
      'cvv',
      'Set-Cookie',
    ]) {
      test('should replace the whole value of $secretKey', () {
        // Arrange
        final body = {secretKey: 'super-secret-value'};

        // Act
        final redactedBody = redactor.redactValue(body) as Map;

        // Assert
        expect(redactedBody[secretKey], SensitiveDataRedactor.redacted);
      });
    }

    test('should mask a secret field nested in lists and maps', () {
      // Arrange
      final body = {
        'sessions': [
          {'refreshToken': 'refresh-value', 'device': 'iPhone'},
        ],
      };

      // Act
      final redactedBody = redactor.redactValue(body) as Map;

      // Assert
      final session = (redactedBody['sessions'] as List).single as Map;
      expect(session['refreshToken'], SensitiveDataRedactor.redacted);
      expect(session['device'], 'iPhone');
    });

    test('should keep a null secret field null', () {
      // Arrange
      final body = {'token': null};

      // Act
      final redactedBody = redactor.redactValue(body) as Map;

      // Assert
      expect(redactedBody['token'], isNull);
    });
  });

  group(
    'redactValue keeps only the last four characters of personal fields',
    () {
      final personalFields = {
        'cardNumber': '4111111111111111',
        'AccountNumber': '0011223344556677',
        'iban': 'IQ98NBIQ850123456789012',
        'nationalId': '199012345678',
        'documentNumber': 'A12345678',
        'phoneNumber': '+9647701234567',
      };
      for (final personalField in personalFields.entries) {
        test(
          'should keep the last four characters of ${personalField.key}',
          () {
            // Arrange
            final body = {personalField.key: personalField.value};

            // Act
            final redactedBody = redactor.redactValue(body) as Map;

            // Assert
            final value = personalField.value;
            expect(
              redactedBody[personalField.key],
              '****${value.substring(value.length - 4)}',
            );
          },
        );
      }

      test('should mask a numeric account number', () {
        // Arrange
        final body = {'account_number': 1234567890};

        // Act
        final redactedBody = redactor.redactValue(body) as Map;

        // Assert
        expect(redactedBody['account_number'], '****7890');
      });

      test('should replace a personal field whole when it is too short', () {
        // Arrange
        final body = {'pan': '123'};

        // Act
        final redactedBody = redactor.redactValue(body) as Map;

        // Assert
        expect(redactedBody['pan'], SensitiveDataRedactor.redacted);
      });

      test('should leave ordinary fields unchanged', () {
        // Arrange
        final body = {'name': 'Shop', 'amount': 25000, 'currency': 'IQD'};

        // Act
        final redactedBody = redactor.redactValue(body);

        // Assert
        expect(redactedBody, body);
      });
    },
  );

  group('redactText masks secrets and personal numbers in free text', () {
    test('should mask a bearer token', () {
      // Arrange
      const text = 'Authorization: Bearer abc.def-ghi_123';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, 'Authorization: Bearer (redacted)');
    });

    test('should mask a JSON web token', () {
      // Arrange
      const text = 'token eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, 'token (redacted)');
    });

    test('should keep the last four digits of a valid card number', () {
      // Arrange
      const text = 'card 4111111111111111 charged';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, 'card ****1111 charged');
    });

    test(
      'should leave a millisecond timestamp readable even when it passes the card check',
      () {
        // Arrange
        const text = 'lastUsedTimestamp 1765000000007';

        // Act
        final redactedText = redactor.redactText(text);

        // Assert
        expect(redactedText, text);
      },
    );

    test('should leave a long number that fails the card check unchanged', () {
      // Arrange
      const text = 'request 1234567890123 done';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, text);
    });

    test('should keep the last four characters of an IBAN', () {
      // Arrange
      const text = 'IBAN IQ98NBIQ850123456789012 linked';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, 'IBAN ****9012 linked');
    });

    test('should keep the last four digits of an international number', () {
      // Arrange
      const text = 'sent to +9647701234567';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, 'sent to ****4567');
    });

    test('should leave a local number alone until the app adds its format', () {
      // Arrange
      const text = 'sent to 07701234567';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, text);
    });

    test('should leave text without sensitive data unchanged', () {
      // Arrange
      const text = 'HTTP 200 https://api.example.com/v1/profile';

      // Act
      final redactedText = redactor.redactText(text);

      // Assert
      expect(redactedText, text);
    });
  });

  group('a redactor built with its own key lists uses only those keys', () {
    test('should mask a custom secret key and leave the default ones', () {
      // Arrange
      const customRedactor = SensitiveDataRedactor(
        secretKeys: {'merchantsecret'},
        partialKeys: {},
      );
      final body = {'merchant_secret': 'value', 'token': 'token-value'};

      // Act
      final redactedBody = customRedactor.redactValue(body) as Map;

      // Assert
      expect(redactedBody['merchant_secret'], SensitiveDataRedactor.redacted);
      expect(redactedBody['token'], 'token-value');
    });
  });

  group('configureAppRules adds the app masking rules', () {
    tearDown(SensitiveDataRedactor.resetAppRules);

    for (final mobileNumber in [
      '+9647701234567',
      '009647701234567',
      '9647701234567',
      '07701234567',
    ]) {
      test('should mask the Iraqi mobile $mobileNumber once added', () {
        // Arrange
        SensitiveDataRedactor.configureAppRules(
          phonePatterns: [
            SensitiveDataRedactor.internationalPhonePattern,
            SensitiveDataRedactor.iraqiMobilePattern,
          ],
        );

        // Act
        final redactedText = SensitiveDataRedactor.standard.redactText(
          'sent to $mobileNumber',
        );

        // Assert
        expect(redactedText, 'sent to ****4567');
      });
    }

    test('should mask an app field named in any spelling', () {
      // Arrange
      SensitiveDataRedactor.configureAppRules(
        extraSecretKeys: const {'merchant_pin'},
        extraPartialKeys: const {'walletId'},
      );

      // Act
      final redacted = SensitiveDataRedactor.standard.redactValue({
        'merchantPin': '1234',
        'wallet-id': 'WAL-998877',
        'name': 'Dev',
      });

      // Assert
      expect(redacted, {
        'merchantPin': SensitiveDataRedactor.redacted,
        'wallet-id': '****8877',
        'name': 'Dev',
      });
    });

    test('should leave the app rules out of a redactor built without them', () {
      // Arrange
      SensitiveDataRedactor.configureAppRules(
        extraSecretKeys: const {'merchantRef'},
        phonePatterns: [SensitiveDataRedactor.iraqiMobilePattern],
      );
      const ownRulesOnly = SensitiveDataRedactor(includesAppRules: false);

      // Act
      final redactedText = ownRulesOnly.redactText('sent to 07701234567');

      // Assert
      expect(ownRulesOnly.isSecretKey('merchantRef'), isFalse);
      expect(SensitiveDataRedactor.standard.isSecretKey('merchantRef'), isTrue);
      expect(redactedText, 'sent to 07701234567');
    });

    test('should go back to the built-in rules on reset', () {
      // Arrange
      SensitiveDataRedactor.configureAppRules(
        extraSecretKeys: const {'merchantRef'},
      );

      // Act
      SensitiveDataRedactor.resetAppRules();

      // Assert
      expect(
        SensitiveDataRedactor.standard.isSecretKey('merchantRef'),
        isFalse,
      );
    });
  });

  group('SensitiveDataRedactor knows common credential names', () {
    for (final key in [
      'X-Api-Key',
      'X-Auth-Token',
      'X-Access-Token',
      'apiKey',
      'clientSecret',
      'privateKey',
      'adminPassword',
    ]) {
      test('should mask $key whole', () {
        // Arrange
        const redactor = SensitiveDataRedactor.standard;

        // Act
        final masked = redactor.redactValue({key: 'sk_live_abc123'});

        // Assert
        expect(masked, {key: SensitiveDataRedactor.redacted});
      });
    }
  });

  group('redactValue masks objects that are not maps or lists', () {
    test('should mask the fields of a model through its toJson', () {
      // Arrange
      final body = {'login': _LoginRequest('alice', 'hunter2')};

      // Act
      final masked = SensitiveDataRedactor.standard.redactValue(body);

      // Assert
      expect(masked, {
        'login': {'user': 'alice', 'password': '(redacted)'},
      });
    });

    test('should turn a date into text that encodes as JSON', () {
      // Arrange
      final body = {'at': DateTime.utc(2026, 12, 10)};

      // Act
      final masked = SensitiveDataRedactor.standard.redactValue(body);

      // Assert
      expect(jsonEncode(masked), '{"at":"2026-12-10T00:00:00.000Z"}');
    });

    test('should say a toJson failed, not fall back to its toString', () {
      // Arrange
      final body = {'login': _BrokenModel()};

      // Act
      final masked = SensitiveDataRedactor.standard.redactValue(body);

      // Assert
      expect(masked, {'login': '(_BrokenModel.toJson failed: StateError)'});
    });
  });

  group('redactText masks key and value pairs named as secrets', () {
    const redactor = SensitiveDataRedactor.standard;

    test('should mask the fields of a state toString', () {
      // Arrange
      const text = 'LoginState(pin: 482913, accessToken: abc.def, step: 2)';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(
        masked,
        'LoginState(pin: (redacted), accessToken: (redacted), step: 2)',
      );
    });

    test('should mask the secret query parameters of a route', () {
      // Arrange
      const route = '/reset-password?token=abc123&otp=482913&lang=en';

      // Act
      final masked = redactor.redactText(route);

      // Assert
      expect(masked, '/reset-password?token=(redacted)&otp=(redacted)&lang=en');
    });

    test('should mask a basic credential with its scheme kept', () {
      // Arrange
      const text = 'Authorization: Basic dXNlcjpwYXNz';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(masked, 'Authorization: Basic (redacted)');
    });

    test('should keep a personal field to its last four characters', () {
      // Arrange
      const text = '{"phone": "07701234567"}';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(masked, '{"phone": "****4567"}');
    });

    test('should leave masked text as it is', () {
      // Arrange
      const text = 'pin: (redacted), phone: ****4567';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(masked, text);
    });
  });

  group('SensitiveDataRedactor keeps error codes readable', () {
    test('should leave a bare code field and mask an OTP code', () {
      // Arrange
      final body = {'code': 'INSUFFICIENT_FUNDS', 'otpCode': '482913'};

      // Act
      final masked = SensitiveDataRedactor.standard.redactValue(body);

      // Assert
      expect(masked, {'code': 'INSUFFICIENT_FUNDS', 'otpCode': '(redacted)'});
    });
  });

  group('redactText masks whole values and long numbers', () {
    const redactor = SensitiveDataRedactor.standard;

    test('should mask an unquoted value with spaces and commas whole', () {
      // Arrange
      const text = 'LoginRequest(password: my secret pass, pin: 12,34)';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(masked, 'LoginRequest(password: (redacted), pin: (redacted))');
    });

    test('should mask a quoted value holding an escaped quote whole', () {
      // Arrange
      const text = r'{"password": "pa\"ss", "name": "x"}';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(masked, '{"password": "(redacted)", "name": "x"}');
    });

    for (final (text, expected) in [
      (
        r'{"d":"{\"password\":\"hunter2\",\"pin\":4821,\"a\":1}"}',
        r'{"d":"{\"password\":\"(redacted)\",\"pin\":(redacted),\"a\":1}"}',
      ),
      (
        r'"{\\\"token\\\":\\\"abc123\\\",\\\"a\\\":\\\"b\\\"}"',
        r'"{\\\"token\\\":\\\"(redacted)\\\",\\\"a\\\":\\\"b\\\"}"',
      ),
      (
        r'{\"password\":\"a\\\"b\\\\\",\"x\":\"y\"}',
        r'{\"password\":\"(redacted)\",\"x\":\"y\"}',
      ),
      (r'{"d":"password=\"cut"}', r'{"d":"password=\"(redacted)"}'),
      (r'"a\npassword: hunter2"', r'"a\npassword: (redacted)'),
      (r'"a\n\"pwd\":\"x1\""', r'"a\n\"pwd\":\"(redacted)\""'),
      (r'"call\n+9647701234567"', r'"call\n****4567"'),
      (r'CORP\token=abc', r'CORP\token=(redacted)'),
    ]) {
      test('should mask the escaped text $text', () {
        // Act
        final masked = redactor.redactText(text);

        // Assert
        expect(masked, expected);
      });
    }

    test('should mask passports, short number names, names and birthdays', () {
      // Arrange
      final body = {
        'secretKey': 'sk_live_1',
        'pwd': 'hunter2',
        'passphrase': 'open sesame',
        'JSESSIONID': 'ABCDEF1234',
        'accountNo': '0012345678',
        'passport_no': 'A1234567',
        'birthDate': '1990-05-01',
        'surname': 'Hussein',
        'middleName': 'Ali',
        'fileName': 'a.png',
        'serialNo': '0012345678',
      };

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {
        'secretKey': '(redacted)',
        'pwd': '(redacted)',
        'passphrase': '(redacted)',
        'JSESSIONID': '(redacted)',
        'accountNo': '****5678',
        'passport_no': '****4567',
        'birthDate': '(redacted)',
        'surname': '(redacted)',
        'middleName': '(redacted)',
        'fileName': 'a.png',
        'serialNo': '0012345678',
      });
    });

    test('should mask a card number kept as a double, as on the web', () {
      // Arrange
      final body = {'ref': 4111111111111111.0, 'amount': 25000000.5};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {'ref': '****1111', 'amount': 25000000.5});
    });

    test('should mask a card number sent as a JSON number', () {
      // Arrange
      final body = {'card': 4111111111111111, 'amount': 250000};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {'card': '****1111', 'amount': 250000});
    });

    test('should keep a millisecond timestamp as a number', () {
      // Arrange
      final body = {'at': 1733800000000};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {'at': 1733800000000});
    });

    for (final key in [
      'customerMobile',
      'senderPhoneNumber',
      'beneficiaryIban',
    ]) {
      test('should keep the last four characters of $key', () {
        // Arrange
        final body = {key: '07701234567'};

        // Act
        final masked = redactor.redactValue(body);

        // Assert
        expect(masked, {key: '****4567'});
      });
    }
  });

  group('redactText masks numbers written in groups', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final (text, expected) in [
      ('card 4111 1111 1111 1111 ok', 'card ****1111 ok'),
      ('4111111111111111 12/27 123', '****1111 12/27 123'),
      ('card 4111 1111 1111 1111 12/27', 'card ****1111 12/27'),
      ('attempt 2 4111111111111111', 'attempt 2 ****1111'),
      ('x5 4111-1111-1111-1111-1', 'x5 ****1111-1'),
      ('25 5500005555555559 4111111111111111', '25 ****5559 ****1111'),
      ('Bearer abc123/Bearer def456', 'Bearer (redacted)Bearer (redacted)'),
      ('sizes 20 30 40 50 60 20 30 40', 'sizes 20 30 40 50 60 20 30 40'),
      ('card 4111-1111-1111-1111 ok', 'card ****1111 ok'),
      ('call +964 770 123 4567 now', 'call ****4567 now'),
      ('iban IQ98 NBIQ 8501 2345 6789 012 linked', 'iban ****9012 linked'),
      ('iban iq98nbiq850123456789012 linked', 'iban ****9012 linked'),
    ]) {
      test('should mask "$text"', () {
        // Arrange

        // Act
        final masked = redactor.redactText(text);

        // Assert
        expect(masked, expected);
      });
    }

    test('should keep an id shaped like an IBAN whose check fails', () {
      // Arrange
      const text = 'id ab12cdef34567890abcd';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(masked, text);
    });
  });

  group('name endings match whole words and flags stay readable', () {
    const redactor = SensitiveDataRedactor.standard;

    test('should keep flags under sensitive-sounding names', () {
      // Arrange
      final body = {'isMobile': true, 'hasToken': false, 'automobile': 'Kia'};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {
        'isMobile': true,
        'hasToken': false,
        'automobile': 'Kia',
      });
    });

    test('should keep a flag in text under a secret name', () {
      // Arrange
      const text = 'Session(hasToken: false, accessToken: abc)';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(masked, 'Session(hasToken: false, accessToken: (redacted))');
    });

    test('should still mask a word-ending key like X-Api-Key', () {
      // Arrange
      final body = {
        'X-Api-Key': 'k',
        'APIKey': 'k',
        'customer_mobile': '07701234567',
      };

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {
        'X-Api-Key': '(redacted)',
        'APIKey': '(redacted)',
        'customer_mobile': '****4567',
      });
    });
  });
  group('redactText masks headers to their end and prefixed names', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final (text, expected) in [
      ('Cookie: a=b; session=abc; c=d&e', 'Cookie: (redacted)'),
      ('{cookie: a=b; session=abc, x-id: 1}', '{cookie: (redacted), x-id: 1}'),
      (
        'Set-Cookie: s=abc; Path=/, t=def\nHost: a',
        'Set-Cookie: (redacted)\nHost: a',
      ),
      (
        'Authorization: Digest username="ali", response="66f", x-id: 1',
        'Authorization: Digest (redacted), x-id: 1',
      ),
      ('cookie=abc&page=2', 'cookie=(redacted)&page=2'),
      ('x {"ns2:pin":"4321","a":1}', 'x {"ns2:pin":"(redacted)","a":1}'),
      ("{'@password': 'hunter2'}", "{'@password': '(redacted)'}"),
      ('ns2%3Apin=4321&a=1', 'ns2%3Apin=(redacted)&a=1'),
      ('{"/v1/auth/token": 3}', '{"/v1/auth/token": 3}'),
      (
        'log {"user.password":"hunter2","a":1}',
        'log {"user.password":"(redacted)","a":1}',
      ),
      ("{'data.user.pin': '4321'}", "{'data.user.pin': '(redacted)'}"),
      (r'{\"user.pin\":\"4321\"}', r'{\"user.pin\":\"(redacted)\"}'),
      ('x {"a.b[password]":"abc"}', 'x {"a.b[password]":"(redacted)"}'),
      ('x {"user.phone":"07701234567"}', 'x {"user.phone":"****4567"}'),
      ('x {"otp.0":"4821"}', 'x {"otp.0":"(redacted)"}'),
      ('otp.0=4821&page.1=2', 'otp.0=(redacted)&page.1=2'),
      ('password[a.b]=abc&c=1', 'password[a.b]=(redacted)&c=1'),
      ('x {"icon.name":"home"}', 'x {"icon.name":"home"}'),
    ]) {
      test('should turn "$text" into "$expected"', () {
        expect(redactor.redactText(text), expected);
        expect(redactor.redactText(expected), expected);
      });
    }
  });

  group('redactText masks passwords of links and push tokens', () {
    const redactor = SensitiveDataRedactor.standard;
    const pushToken = 'dGhpc0lz:APA91bGx0123456789abcdefghijklmnop-_';

    for (final (text, expected) in [
      (
        'GET https://ali:hunter2@10.0.0.5:8080/x failed',
        'GET https://ali:(redacted)@10.0.0.5:8080/x failed',
      ),
      ('https://ali:hunter2@localhost/x', 'https://ali:(redacted)@localhost/x'),
      ('postgres://app:p@ss@db/main', 'postgres://app:(redacted)@db/main'),
      ('redis://:hunter2@cache', 'redis://:(redacted)@cache'),
      (
        'https://ali:hunter2@api.example.com',
        'https://ali:(redacted)@api.example.com',
      ),
      (
        r'{"u":"https:\/\/ali:hunter2@10.0.0.5\/x"}',
        r'{"u":"https:\/\/ali:(redacted)@10.0.0.5\/x"}',
      ),
      (
        'next=https%3A%2F%2Fali%3Ahunter2%4010.0.0.5%2Fx',
        'next=https%3A%2F%2Fali%3A(redacted)%4010.0.0.5%2Fx',
      ),
      (
        'next=https%3A%2F%2Fdb%3A8080%2Fx%3Fq%3Da%40b',
        'next=https%3A%2F%2Fdb%3A8080%2Fx%3Fq%3Da%40b',
      ),
      (
        'clone https://ghpA1b2C3d4E5f6@10.0.0.5/repo',
        'clone https://(redacted)@10.0.0.5/repo',
      ),
      ('ssh://developer@10.0.0.5/repo', 'ssh://developer@10.0.0.5/repo'),
      ('http://localhost:8080/a@b', 'http://localhost:8080/a@b'),
      ('http://10.0.0.5:8080 a@b', 'http://10.0.0.5:8080 a@b'),
      ('push $pushToken sent', 'push (redacted) sent'),
      ('{"fcm":"$pushToken"}', '{"fcm":"(redacted)"}'),
    ]) {
      test('should turn "$text" into "$expected"', () {
        expect(redactor.redactText(text), expected);
        expect(redactor.redactText(expected), expected);
      });
    }
  });

  group('redactText masks what is escaped', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final (text, expected) in [
      (
        'GET /in?to=https%3A%2F%2Fa.example%2Fcb%3Ftoken%3Dabc123&lang=ar',
        'GET /in?to=https%3A%2F%2Fa.example%2Fcb%3Ftoken%3D(redacted)&lang=ar',
      ),
      ('q=%2B9647701234567&n=1', 'q=****4567&n=1'),
      ('q=card+4111%201111+1111+1111', 'q=card+****1111'),
      (
        'data=%7B%22pin%22%3A%224821%22%7D',
        'data=%7B%22pin%22%3A%22(redacted)%22%7D',
      ),
      ('x=token%253Dabc123', 'x=token%253D(redacted)'),
      ('x=token%3Dabc%D8', 'x=token%3D(redacted)'),
      (
        r'{"b":"{\u0022pin\u0022:\u00224821\u0022}"}',
        r'{"b":"{\"pin\":\"(redacted)\"}"}',
      ),
      (r'{"m":"call \u002B9647701234567"}', '{"m":"call ****4567"}'),
      (r'{"x":"<pin>4821<\/pin>"}', '{"x":"<pin>(redacted)</pin>"}'),
      ('&lt;pin&gt;4821&lt;/pin&gt;', '<pin>(redacted)</pin>'),
    ]) {
      test('should turn "$text" into "$expected"', () {
        expect(redactor.redactText(text), expected);
        expect(redactor.redactText(expected), expected);
      });
    }

    for (final text in [
      'q=%D8%B7%D9%84%D8%A8+5&page=2',
      '100% done, 50%25 off, 45%de',
      'to=https%3A%2F%2Fa.example%2Forders%3Fpage%3D2',
      r'{"m":"a \u0022quoted\u0022 word <\/b>"}',
      'a &lt;b&gt; c &amp; d',
    ]) {
      test('should keep "$text" as it was written', () {
        expect(redactor.redactText(text), text);
      });
    }
  });

  group('redactProse masks what a tester pasted, not what they wrote', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final (text, expected) in [
      (
        'opened https://a.b/cb?token=abc123 and it froze',
        'opened https://a.b/cb?token=(redacted) and it froze',
      ),
      (
        'wrong pin: app froze, body {"password":"hunter2","n":1} then ok',
        'wrong pin: app froze, body {"password":"(redacted)","n":1} then ok',
      ),
      (
        'curl -H "X-Api-Key: abc123" https://a.b',
        'curl -H "X-Api-Key: (redacted)" https://a.b',
      ),
      (
        'Cookie: sid=abc\nthe otp: never came',
        'Cookie: (redacted)\nthe otp: never came',
      ),
      ('X-Auth-Token: abc123', 'X-Auth-Token: (redacted)'),
      ('sent <pin>4821</pin> twice', 'sent <pin>(redacted)</pin> twice'),
      ('with token=abc123 it works', 'with token=(redacted) it works'),
      ('search %2B9647701234567 fails', 'search ****4567 fails'),
      ('call +9647701234567', 'call ****4567'),
    ]) {
      test('should turn "$text" into "$expected"', () {
        expect(redactor.redactProse(text), expected);
      });
    }

    for (final text in [
      'wrong pin: app froze',
      'password: I typed it twice and nothing happened',
      'sign-in: the button (top) does nothing',
      'الرقم السري: ما يشتغل بعد التحديث',
      'score = 5, 100% of the time',
    ]) {
      test('should keep "$text"', () {
        expect(redactor.redactProse(text), text);
      });
    }
  });

  group('redactText keeps the words of a validation message', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final text in [
      'pin: required',
      'OTP: Expired',
      'phone: missing, name: empty',
      '{"password":"invalid"}',
      'SELECT id FROM users WHERE pin = ?',
    ]) {
      test('should keep "$text"', () {
        expect(redactor.redactText(text), text);
      });
    }

    test('should still mask a value that only starts with one', () {
      expect(redactor.redactText('pin: required1'), 'pin: (redacted)');
    });

    test('should keep them in decoded JSON too', () {
      // Arrange
      const body = {'pin': 'required', 'phone': 'invalid', 'token': 'abc'};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {
        'pin': 'required',
        'phone': 'invalid',
        'token': SensitiveDataRedactor.redacted,
      });
    });
  });

  group('redactText keeps the status of a route', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final text in [
      'POST /v1/auth/token: 200 OK (120 ms)',
      '<-- https://api.example.com/v1/otp: 401',
      'path=/reset-password: 500',
    ]) {
      test('should keep "$text"', () {
        expect(redactor.redactText(text), text);
      });
    }

    for (final (text, expected) in [
      ('/v1/otp: 4821', '/v1/otp: (redacted)'),
      ('/v1/otp: 482 913', '/v1/otp: (redacted)'),
      ('/v1/cvv: 123', '/v1/cvv: (redacted)'),
      ('user/pin: 482', 'user/pin: (redacted)'),
      ('"a"/token: abc', '"a"/token: (redacted)'),
      ("'x'@pin=4821", "'x'@pin=(redacted)"),
      ('otp: 482', 'otp: (redacted)'),
      ('/v1/token: 200, pin: 1234', '/v1/token: 200, pin: (redacted)'),
    ]) {
      test('should turn "$text" into "$expected"', () {
        expect(redactor.redactText(text), expected);
      });
    }
  });

  group('SensitiveDataRedactor follows the app rules set later', () {
    tearDown(SensitiveDataRedactor.resetAppRules);

    test('should mask a name seen before it became an app rule', () {
      // Arrange
      const redactor = SensitiveDataRedactor.standard;
      expect(redactor.isSecretKey('merchantCode'), isFalse);

      // Act
      SensitiveDataRedactor.configureAppRules(
        extraSecretKeys: {'merchantCode'},
      );

      // Assert
      expect(redactor.isSecretKey('merchantCode'), isTrue);
      SensitiveDataRedactor.resetAppRules();
      expect(redactor.isSecretKey('merchantCode'), isFalse);
    });
  });

  group('SensitiveDataRedactor knows fintech field names', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final key in [
      'transactionPin',
      'newPin',
      'confirmPin',
      'cardPin',
      'walletPin',
      'smsOtp',
      'otpValue',
      'X-OTP',
      'cardCvv',
      'securityCode',
      'newPasscode',
      'tpin',
      'X-Session-Id',
      'sessionId',
      'sid',
      'csrf',
      'X-XSRF',
      'nonce',
      'expiry',
      'expiryDate',
      'cardExpiry',
      'expDate',
      'newPinCode',
      'confirmPinCode',
      'transactionOtpCode',
      'smsVerificationCode',
      'emailVerificationCode',
      'newPinValue',
      'resendOtpValue',
      'totp',
      'hotp',
      'tokens',
      'passwords',
      'passwordNew',
      'pin_new',
      'pinHash',
      'tokenValue',
      'jwt',
      'encryptionKey',
      'recoveryCodes',
      'accessCode',
      'seedPhrase',
      'code_verifier',
      'x-csrftoken',
      'cookies',
      'track2',
      'expiryMonth',
      'cardHolder',
      'nameOnCard',
      'otp.0',
      'ns2:pin',
      '@password',
      'user/password',
      'data->pin',
      'password:',
      'userpassword',
      'NEWPASSWORD',
      'authtoken',
      'loginotp',
      'userpin',
      'customerfirstname',
      'user.pins.pin.1',
      'pin_1',
      'otp.0.12',
      'user.password?!',
    ]) {
      test('should mask $key whole', () {
        // Arrange
        final body = {key: '4821'};

        // Act
        final masked = redactor.redactValue(body);

        // Assert
        expect(masked, {key: SensitiveDataRedactor.redacted});
      });
    }

    for (final key in [
      'email',
      'customerEmail',
      'telephone',
      'passport',
      'civilId',
      'ibanNumber',
    ]) {
      test('should keep the last four characters of $key', () {
        // Arrange
        final body = {key: 'personal-value-7788'};

        // Act
        final masked = redactor.redactValue(body);

        // Assert
        expect(masked, {key: '****7788'});
      });
    }

    for (final key in [
      'fullName',
      'cardHolderName',
      'firstName',
      'last_name',
      'dob',
      'dateOfBirth',
    ]) {
      test('should mask $key whole, in fields and in text', () {
        // Act
        final masked = redactor.redactValue({key: 'Ahmed'});
        final text = redactor.redactText('$key: Ahmed');

        // Assert
        expect(masked, {key: SensitiveDataRedactor.redacted});
        expect(text, '$key: ${SensitiveDataRedactor.redacted}');
      });
    }

    for (final key in [
      'spin',
      'mapping',
      'fileName',
      'ipAddress',
      'routeName',
      'name',
      'exp',
      'code',
      'errorCode',
      'statusCode',
      'countryCode',
      'promoCode',
      'pinCodeRequired',
      'pins',
      'passes',
      'microphone',
      'automobile',
      'ns2:status',
      '/v1/auth/token',
      'POST /v1/auth/token',
      'https://example.com/token',
      'v1.2',
    ]) {
      test('should leave $key readable', () {
        // Arrange
        final body = {key: 'plain-value'};

        // Act
        final masked = redactor.redactValue(body);

        // Assert
        expect(masked, {key: 'plain-value'});
      });
    }

    test('should mask a fintech field named in free text', () {
      // Arrange
      const text = 'Transfer(transactionPin: 4821, smsOtp=482913, amount: 5)';

      // Act
      final masked = redactor.redactText(text);

      // Assert
      expect(
        masked,
        'Transfer(transactionPin: (redacted), smsOtp=(redacted), amount: 5)',
      );
    });
  });

  group('redactText masks email addresses and more card numbers', () {
    const redactor = SensitiveDataRedactor.standard;

    for (final (text, expected) in [
      ('Signed in as user@example.com', 'Signed in as ****@example.com'),
      ('to: first.last+qa@mail.example.co.uk.', 'to: ****@mail.example.co.uk.'),
      ('asset icon@2x.png loaded', 'asset icon@2x.png loaded'),
      ('card 500000000017 used', 'card ****0017 used'),
      ('card 6221260000000000019 used', 'card ****0019 used'),
      ('card 4222222222222 used', 'card ****2222 used'),
      ('card 2221000000000009 used', 'card ****0009 used'),
      ('card 2221 0000 0000 0009 used', 'card ****0009 used'),
      ('ref 500000000018 kept', 'ref 500000000018 kept'),
      ('order 12345678901 kept', 'order 12345678901 kept'),
      // Luhn-valid, but not a card scheme's first digit or 12-digit shape.
      ('ref 9210000000001237 kept', 'ref 9210000000001237 kept'),
      ('ref 1000000000000000009 kept', 'ref 1000000000000000009 kept'),
      ('rrn 400000000002 kept', 'rrn 400000000002 kept'),
      ('rrn 520000000007 kept', 'rrn 520000000007 kept'),
    ]) {
      test('should turn "$text" into "$expected"', () {
        // Arrange

        // Act
        final masked = redactor.redactText(text);

        // Assert
        expect(masked, expected);
      });
    }
  });

  group('redactText keeps timestamps that pass the card check', () {
    const redactor = SensitiveDataRedactor.standard;
    // Eight years ahead, so the first digit is a card scheme's (2).
    final future = DateTime.now().add(const Duration(days: 8 * 365));

    for (final (unit, digits) in [
      ('milliseconds', '${future.millisecondsSinceEpoch}'),
      ('microseconds', '${future.microsecondsSinceEpoch}'),
      ('nanoseconds', '${future.microsecondsSinceEpoch}000'),
    ]) {
      test('should keep a timestamp in $unit readable', () {
        // Arrange
        final text = 'at ${_withLuhnCheckDigit(digits)} done';

        // Act
        final masked = redactor.redactText(text);

        // Assert
        expect(masked, text);
      });
    }

    group('with a fixed clock', () {
      // 2035-01-01T00:00:00Z in milliseconds, Luhn-valid.
      const digits = '2051222400005';
      tearDown(() => SensitiveDataRedactor.clock = DateTime.now);

      test('should keep it readable within ten years of now', () {
        // Arrange
        SensitiveDataRedactor.clock = () => DateTime.utc(2030);

        // Act
        final masked = redactor.redactText('at $digits');

        // Assert
        expect(masked, 'at $digits');
      });

      test('should mask it as a card number further from now', () {
        // Arrange
        SensitiveDataRedactor.clock = () => DateTime.utc(2010);

        // Act
        final masked = redactor.redactText('at $digits');

        // Assert
        expect(masked, isNot(contains(digits)));
      });
    });
  });
}

/// [digits] with its last digit changed so its Luhn check holds.
String _withLuhnCheckDigit(String digits) {
  for (var checkDigit = 0; checkDigit < 10; checkDigit++) {
    final candidate = '${digits.substring(0, digits.length - 1)}$checkDigit';
    var sum = 0;
    for (var index = 0; index < candidate.length; index++) {
      var digit = int.parse(candidate[candidate.length - 1 - index]);
      if (index.isOdd) digit = digit * 2 > 9 ? digit * 2 - 9 : digit * 2;
      sum += digit;
    }
    if (sum % 10 == 0) return candidate;
  }
  throw StateError('unreachable');
}

class _LoginRequest {
  _LoginRequest(this.user, this.password);

  final String user;
  final String password;

  Map<String, Object?> toJson() => {'user': user, 'password': password};
}

class _BrokenModel {
  Map<String, Object?> toJson() => throw StateError('broken');

  @override
  String toString() => '_BrokenModel(password: hunter2)';
}
