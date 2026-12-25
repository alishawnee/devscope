import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_test_helpers.dart';

/// A set with one endpoint answering [body] (YAML flow), under [manifest].
DevMockSet setWithBody(
  String body, {
  String manifest = 'version: 1\n',
  Map<String, String> extra = const {},
}) => mockSetOf(
  {
    'a.yaml':
        'request: {method: GET, path: /a}\n'
        'responses:\n  - name: ok\n    body: $body\n',
  },
  manifest: manifest,
  extra: extra,
);

void main() {
  const check = DevMockPrivacyCheck();

  group('DevMockPrivacyCheck finds real-looking data', () {
    for (final (body, kind) in [
      ('{contact: "+9647701234567"}', DevMockPrivacyKind.phone),
      ('{note: "mail real.person@gmail.com"}', DevMockPrivacyKind.email),
      ('{card: "4111 1111 1111 1111"}', DevMockPrivacyKind.cardOrIban),
      (
        '{jwt: "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl"}',
        DevMockPrivacyKind.token,
      ),
      ('{nationalId: "19876543210"}', DevMockPrivacyKind.personalField),
      ('{apiKey: a8F3kd92LmQ0zXv7Bn4Tq1Wy}', DevMockPrivacyKind.secretValue),
    ]) {
      test('should find ${kind.name} in $body', () {
        // Act
        final findings = check.findings(setWithBody(body));

        // Assert
        final finding = findings.single;
        expect(finding.kind, kind);
        expect(finding.file, 'endpoints/a.yaml');
        expect(finding.keyPath, startsWith('responses[0].body.'));
        expect(finding.masked, isNot(contains(finding.value)));
      });
    }

    for (final (body, kind) in [
      (
        "'<r><token>a8F3kd92LmQ0zXv7Bn4Tq1Wy</token></r>'",
        DevMockPrivacyKind.secretValue,
      ),
      (
        "'access_token=a8F3kd92LmQ0zXv7Bn4Tq1Wy%3D&a=1'",
        DevMockPrivacyKind.secretValue,
      ),
      (
        "'<n:nationalId>19876543210</n:nationalId>'",
        DevMockPrivacyKind.personalField,
      ),
    ]) {
      test('should find ${kind.name} in the text $body', () {
        // Act
        final finding = check.findings(setWithBody(body)).single;

        // Assert
        expect(finding.kind, kind);
        expect(finding.masked, isNot(contains('a8F3kd92')));
      });
    }

    for (final body in [
      "'<token>{{fake.token}}</token><pin>1234</pin>'",
      "'phone: call us before 2026-12-24 10:00:00'",
      "'token=test-token&a=1'",
    ]) {
      test('should leave the text $body alone', () {
        expect(check.findings(setWithBody(body)), isEmpty);
      });
    }

    test('should find a phone in the names of an endpoint file', () {
      // Arrange
      final set = mockSetOf({
        'a.yaml':
            'id: card.4111111111111111\n'
            'request: {method: GET, path: /a}\n'
            'responses:\n'
            '  - name: "+9647701234567"\n'
            '    when: {query: {"+9647701234567": 1}}\n'
            '    body: ok\n',
      });

      // Act
      final findings = check.findings(set);

      // Assert
      expect(findings.map((finding) => finding.keyPath), [
        'id',
        'responses[0].name',
        'responses[0].when.query.<key>',
      ]);
    });

    test('should make each finding an error under strict', () {
      // Act
      final set = setWithBody('{contact: "+9647701234567"}');

      // Assert
      final issue = set.errors.single;
      expect(issue.keyPath, 'responses[0].body.contact');
      expect(issue.message, contains('a real phone number'));
      expect(issue.message, contains('allow:'));
      expect(issue.message, isNot(contains('9647701234567')));
      // Privacy findings leave the endpoint in.
      expect(set.endpoints, hasLength(1));
    });

    test('should warn under warn and say nothing under off', () {
      // Act
      final warn = setWithBody(
        '{contact: "+9647701234567"}',
        manifest: 'version: 1\nredaction: warn\n',
      );
      final off = setWithBody(
        '{contact: "+9647701234567"}',
        manifest: 'version: 1\nredaction: off\n',
      );

      // Assert
      expect(warn.issues.single.severity, DevMockIssueSeverity.warning);
      expect(off.issues, isEmpty);
    });

    test('should check headers, when values and body files', () {
      // Act
      final set = mockSetOf(
        {
          'a.yaml': '''
request: {method: POST, path: /a}
responses:
  - name: ok
    when: {body: {user: {phone: "+9647701234567"}}}
    headers: {X-Contact: "someone@gmail.com"}
    bodyFile: bodies/a.json
''',
        },
        extra: {'bodies/a.json': '{"iban": "GB82 WEST 1234 5698 7654 32"}'},
      );

      // Assert
      final where = {
        for (final finding in check.findings(set))
          '${finding.file} ${finding.keyPath}': finding.kind,
      };
      expect(where, {
        'endpoints/a.yaml responses[0].headers.X-Contact':
            DevMockPrivacyKind.email,
        'endpoints/a.yaml responses[0].when.body.user.phone':
            DevMockPrivacyKind.phone,
        'bodies/a.json iban': DevMockPrivacyKind.cardOrIban,
      });
    });

    test('should find a real number that holds a short fake value', () {
      // Arrange
      const manifest = 'version: 1\nfake: {pin: "1111", part: "111111"}\n';

      for (final body in [
        '{ref: "4111111111111111"}',
        '{ref: "4111 1111 1111 1111"}',
        '{ref: "3782 822463 10005", other: "4111 111111 111111"}',
        '{contact: "+9647701111234"}',
      ]) {
        // Act
        final findings = check.findings(setWithBody(body, manifest: manifest));

        // Assert
        expect(findings, isNotEmpty, reason: body);
      }
    });

    test('should find data used as a field name, without writing it', () {
      // Act
      final findings = check.findings(
        setWithBody('{balances: {"+9647701234567": {iqd: 5}}}'),
      );

      // Assert
      expect(findings.single.kind, DevMockPrivacyKind.phone);
      expect(findings.single.keyPath, 'responses[0].body.balances.<key>');
    });

    test('should find numbers typed with Arabic digits', () {
      // Act
      final findings = check.findings(
        setWithBody('{a: "+٩٦٤٧٧٠١٢٣٤٥٦٧", b: "٤١١١١١١١١١١١١١١١"}'),
      );

      // Assert
      expect(findings.map((finding) => finding.kind), [
        DevMockPrivacyKind.phone,
        DevMockPrivacyKind.cardOrIban,
      ]);
    });

    test('should find an email whose name holds a fake value', () {
      // Act
      final findings = check.findings(
        setWithBody(
          '{contact: "ali.7654321@gmail.com"}',
          manifest: 'version: 1\nfake: {id: "7654321"}\n',
        ),
      );

      // Assert
      expect(findings.single.kind, DevMockPrivacyKind.email);
    });

    test('should check paths, path parameters, body text and state', () {
      // Act
      final set = mockSetOf(
        {
          'a.yaml': '''
request: {method: GET, path: "/cards/4111111111111111"}
state: owner
initialState: "+9647701234567"
responses:
  - name: ok
    when:
      bodyText: {contains: "someone@gmail.com"}
      state: {owner: "+9647701234568"}
    setState: {owner: "+9647701234569"}
''',
          'b.yaml': '''
request: {method: GET, path: "/users/{phone}"}
responses:
  - name: ok
    when: {pathParams: {phone: "+9647701234567"}}
''',
          'c.yaml': '''
request: {method: GET, pathPattern: '/cards/4111111111111111/[a-z]+'}
responses: [{name: ok}]
''',
        },
        extra: {
          'scenarios/s.yaml': 'name: S\nstate: {owner: "+9647701234567"}\n',
        },
      );

      // Assert
      expect(
        [
          for (final finding in check.findings(set))
            '${finding.file} ${finding.keyPath}',
        ],
        unorderedEquals([
          'endpoints/a.yaml request.path',
          'endpoints/a.yaml initialState',
          'endpoints/a.yaml responses[0].when.bodyText',
          'endpoints/a.yaml responses[0].when.state.owner',
          'endpoints/a.yaml responses[0].setState.owner',
          'endpoints/b.yaml responses[0].when.pathParams.phone',
          'endpoints/c.yaml request.pathPattern',
          'scenarios/s.yaml state.owner',
        ]),
      );
    });

    test('should find local formats given as extra phone patterns', () {
      // Arrange
      final local = DevMockPrivacyCheck(
        extraPhonePatterns: [SensitiveDataRedactor.iraqiMobilePattern],
      );
      final set = setWithBody(
        '{mobile: "07701234567"}',
        manifest: 'version: 1\nredaction: off\n',
      );

      // Act
      final findings = local.findings(set);

      // Assert
      expect(findings.single.kind, DevMockPrivacyKind.phone);
    });
  });

  group('DevMockPrivacyCheck leaves fake data alone', () {
    test('should not report fake values, allowed values or templates', () {
      // Act
      final set = setWithBody(
        '{a: "+9647700000001", b: "4111111111111111", c: "{{fake.phone}}", '
        'd: "buyer@example.com", e: "a@shop.test", f: "Bearer fake-token", '
        'phone: "000-0000000", token: fake-token-123456789012345678}',
        manifest: '''
version: 1
fake: {phone: "+9647700000001"}
allow: ["4111111111111111"]
''',
      );

      // Assert
      expect(set.issues, isEmpty, reason: set.issues.join('\n'));
    });

    test('should accept an allowed value inside a longer text', () {
      // Act
      final set = setWithBody(
        '{a: "Card 4111111111111111, paid", b: "call +964 7700000001 now", '
        'c: "1111", pin: "1111"}',
        manifest: '''
version: 1
fake: {phone: "+964 7700000001", pin: "1111"}
allow: ["4111111111111111"]
''',
      );

      // Assert
      expect(set.issues, isEmpty, reason: set.issues.join('\n'));
    });

    test('should not report short codes, amounts or ids', () {
      // Act
      final set = setWithBody(
        '{otp: "123456", pin: "1234", amount: 1250000, orderId: 98765, '
        'createdAt: 1767323045000}',
      );

      // Assert
      expect(set.issues, isEmpty, reason: set.issues.join('\n'));
    });

    test('should check the comments of a file with Windows line ends', () {
      // Act
      final set = DevMockSet.load({
        'dev_mocks.yaml': 'version: 1\r\n',
        'endpoints/a.yaml':
            '# owner +9647701112223\r\n'
            'request: {method: GET, path: /a}\r\n'
            'responses: [{name: ok}]\r\n',
      });

      // Assert
      expect(set.errors.single.line, 1);
    });

    test('should report a number after a # in a value once', () {
      // Arrange
      const start = 'request: {method: GET, path: /a}\nresponses:\n';

      for (final body in [
        '    body: {note: "call #1 #+9647701112223"}\n',
        '    body: |\n      call #+9647701112223\n',
      ]) {
        // Act
        final set = mockSetOf({'a.yaml': '$start  - name: ok\n$body'});

        // Assert
        expect(set.errors, hasLength(1), reason: body);
      }
    });

    test('should not take a date in a personal field for a number', () {
      for (final (value, count) in [
        ('1990-05-01', 0),
        ('1990-05-01T00:00:00Z', 0),
        ('01/05/1990', 0),
        ('1990-45-01', 1),
        ('19876543210', 1),
      ]) {
        // Act
        final set = setWithBody('{birthDate: "$value"}');

        // Assert
        expect(set.errors, hasLength(count), reason: value);
      }
    });

    test('should not let a short allowed value hide a phone number', () {
      // Act
      final set = setWithBody(
        '{note: "+964 770 111 2223"}',
        manifest: 'version: 1\nallow: ["+964"]\n',
      );

      // Assert
      expect(set.errors, hasLength(1));
    });

    test('should report comments and body files no mock uses', () {
      // Act
      final set = DevMockSet.load({
        'dev_mocks.yaml': 'version: 1 # test, not +9647701112223\n',
        'endpoints/a.yaml':
            '# owner: real.person@gmail.com\n'
            'request: {method: GET, path: /a}\n'
            'responses: [{name: ok, body: "Order #12"}] # fine\n',
        'bodies/old.json': '{"email": "real.person@gmail.com"}',
      });

      // Assert
      expect(
        [for (final issue in set.errors) '${issue.file}:${issue.line}'],
        unorderedEquals([
          'dev_mocks.yaml:1',
          'endpoints/a.yaml:1',
          'bodies/old.json:null',
        ]),
      );
    });

    test('should not take the decimals of a number for a card', () {
      // Act
      final set = setWithBody(
        '{rate: 181.61707657677718, text: "181.61707657677718"}',
      );

      // Assert
      expect(set.issues, isEmpty, reason: set.issues.join('\n'));
      expect(check.scanText('61707657677718'), isNotEmpty);
    });

    test('should report phones without quotes and in descriptions', () {
      // Act
      final set = DevMockSet.load(
        {
          'dev_mocks.yaml': 'version: 1\nallow: [07709998887]\n',
          'endpoints/a.yaml':
              'description: ask real.person@gmail.com\n'
              'request: {method: GET, path: /a}\n'
              'responses:\n'
              '  - name: ok\n'
              '    description: owner +9647701112223\n'
              '    body: {a: 07701112223, b: 07709998887, c: 0012}\n',
          'scenarios/s.yaml': 'description: for +9647701112223\n',
        },
        privacyCheck: DevMockPrivacyCheck(
          extraPhonePatterns: [SensitiveDataRedactor.iraqiMobilePattern],
        ),
      );

      // Assert
      expect(
        [for (final issue in set.errors) '${issue.file} ${issue.keyPath}'],
        unorderedEquals([
          'endpoints/a.yaml description',
          'endpoints/a.yaml responses[0].description',
          'endpoints/a.yaml responses[0].body.a',
          'scenarios/s.yaml description',
        ]),
      );
    });

    test('should scan plain values for importers', () {
      // Act
      final findings = check.scanValue({
        'user': {'email': 'real.person@gmail.com', 'name': 'Test'},
      }, file: 'import.json');

      // Assert
      expect(findings.single.keyPath, 'user.email');
      expect(findings.single.value, 'real.person@gmail.com');
      expect(
        check.scanText('call +9647701234567 now').single.kind,
        DevMockPrivacyKind.phone,
      );
    });

    for (final (text, kind) in [
      (
        'https://a.b/in?to=https%3A%2F%2Fa.b%2Fcb%3Ftoken%3D'
            'a8F3kd92LmQ0zXv7Bn4Tq1WyPp55',
        DevMockPrivacyKind.secretValue,
      ),
      ('q=%2B9647701234567', DevMockPrivacyKind.phone),
      ('x=card%204111%201111%201111%201111', DevMockPrivacyKind.cardOrIban),
      (
        r'{\u0022m\u0022:\u0022\u002B9647701234567\u0022}',
        DevMockPrivacyKind.phone,
      ),
      (
        '&lt;token&gt;a8F3kd92LmQ0zXv7Bn4Tq1WyPp55&lt;/token&gt;',
        DevMockPrivacyKind.secretValue,
      ),
    ]) {
      test('should report what is escaped in "$text"', () {
        // Arrange

        // Act
        final finding = check.scanText(text, file: 'a.yaml').single;

        // Assert
        expect(finding.kind, kind);
        expect(finding.file, 'a.yaml');
        expect(finding.value, text);
      });
    }

    for (final (name, text) in [
      ('a file', 'file:${'a1B2c3D4' * 8000}'),
      ('a file and an email', '${'a1B2c3D4' * 8000} to real@gmail.com'),
      ('escaped words', 'q=${'%20a1B2' * 8000}'),
      ('open braces', 'n: ${'{' * 64000}'),
      ('JWT starts', 'n: ${'eyJa' * 16000}'),
    ]) {
      test('should read $name kept as one long word quickly', () {
        // Arrange
        final watch = Stopwatch()..start();

        // Act
        final findings = check.scanText(text);

        // Assert
        expect(findings, hasLength(text.contains('@') ? 1 : 0));
        // Milliseconds; minutes when read again from each character.
        expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      });
    }

    test('should accept test emails joined by an escaped comma', () {
      expect(
        check.scanText('to=a.user@example.com%2Cb.user@example.com'),
        isEmpty,
      );
    });

    test('should accept a test email with a very long name', () {
      expect(check.scanText('${'long.name' * 12}@example.com'), isEmpty);
    });

    test('should not report encoded text that holds nothing real', () {
      expect(
        check.scanText(
          'https://a.b/x?q=%D8%B7%D9%84%D8%A8&to=%2Forders%3Fp%3D2',
        ),
        isEmpty,
      );
    });
  });
}
