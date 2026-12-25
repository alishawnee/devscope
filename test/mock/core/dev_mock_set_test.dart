import 'package:devscope/dev_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_test_helpers.dart';

const String okEndpoint = '''
request: {method: GET, path: /a}
responses: [{name: ok}]
''';

void main() {
  group('DevMockSet.load on two files of one path', () {
    for (final (first, second, isHidden) in [
      ('method: ANY, path: /a', 'method: GET, path: /a', true),
      (
        'method: GET, path: /ملف',
        'method: GET, path: /%D9%85%D9%84%D9%81',
        true,
      ),
      ('method: GET, path: "/a/{id}"', 'method: GET, path: "/a/{key}"', true),
      ('method: GET, path: /a', 'method: POST, path: /a', false),
      ('method: GET, path: "/a/{id}"', 'method: GET, path: /a/me', false),
    ]) {
      test('should ${isHidden ? '' : 'not '}warn for $first and $second', () {
        // Act
        final set = DevMockSet.load({
          'dev_mocks.yaml': 'version: 1',
          'endpoints/a.yaml': 'request: {$first}\nresponses: [{name: ok}]\n',
          'endpoints/b.yaml': 'request: {$second}\nresponses: [{name: ok}]\n',
        });

        // Assert
        expect(set.hasErrors, isFalse, reason: '${set.issues}');
        expect(
          set.issues.map((issue) => issue.file),
          isHidden ? ['endpoints/b.yaml'] : isEmpty,
        );
      });
    }
  });

  group('DevMockSet.load on example/mocks', () {
    test('should read the fake shop API without any issue', () {
      // Act
      final set = loadExampleMocks();

      // Assert
      expect(set.issues, isEmpty, reason: set.issues.join('\n'));
      expect(set.manifest.name, 'Shop API (fake)');
      expect(set.endpoints.map((endpoint) => endpoint.id), [
        'auth.otp_request',
        'auth.otp_verify',
        'auth.pin_confirm',
        'orders.create',
        'orders.status',
        'products.get',
        'products.list',
        'reports.sales',
        'static.asset',
      ]);
      expect(set.scenarios.map((scenario) => scenario.id), [
        'happy_path',
        'pin_locked',
        'slow_network',
      ]);
      expect(set.files.keys, contains('bodies/product.json'));
    });

    test('should find endpoints by id or route, and scenarios', () {
      // Arrange
      final set = loadExampleMocks();

      // Assert
      expect(set.endpoint('products.get')!.request.path, '/v1/products/{id}');
      expect(set.endpoint('GET /v1/products/{id}')!.id, 'products.get');
      expect(set.endpoint('HEAD /v1/products')!.id, 'products.list');
      expect(set.endpoint('nope'), isNull);
      expect(set.scenario('PIN locked')!.id, 'pin_locked');
    });
  });

  group('DevMockSet.load finds the root and the files', () {
    test('should use the folder of dev_mocks.yaml as the root', () {
      // Act
      final set = DevMockSet.load({
        'assets/mocks/dev_mocks.yaml': 'version: 1',
        'assets/mocks/endpoints/a.yaml': okEndpoint,
        'assets/mocks/.generated/wiremock/mappings/a.json': '{',
        'assets/other/endpoints/b.yaml': 'not: read',
        r'assets\mocks\bodies\x.json': '{}',
      });

      // Assert
      expect(set.issues, isEmpty, reason: set.issues.join('\n'));
      expect(set.root, 'assets/mocks/');
      expect(set.endpoints.single.id, 'a');
      expect(set.files.keys, [
        'bodies/x.json',
        'dev_mocks.yaml',
        'endpoints/a.yaml',
      ]);
    });

    test('should report a missing dev_mocks.yaml and still read endpoints', () {
      // Act
      final set = DevMockSet.load({'endpoints/a.yaml': okEndpoint});

      // Assert
      final issue = set.errors.single;
      expect(issue.file, 'dev_mocks.yaml');
      expect(issue.message, contains('version: 1'));
      expect(set.endpoints, hasLength(1));
      expect(set.throwIfInvalid, throwsA(isA<DevMockException>()));
    });

    test('should note a data file outside endpoints and scenarios', () {
      // Act
      final set = mockSetOf({}, extra: {'stray.yaml': okEndpoint});

      // Assert
      expect(set.issues.single.severity, DevMockIssueSeverity.info);
      expect(set.issues.single.file, 'stray.yaml');
      expect(set.hasErrors, isFalse);
    });

    test('should leave out files that are not mocks', () {
      // Act
      final set = mockSetOf(
        {'a.yaml': okEndpoint},
        extra: {
          'README.md': '# Mocks',
          'notes.txt': 'todo',
          'fixtures/x.json': '{}',
          'bodies/x.json': '{}',
          'endpoints/README.md': '# Endpoints',
        },
      );

      // Assert
      expect(set.files.keys, [
        'bodies/x.json',
        'dev_mocks.yaml',
        'endpoints/a.yaml',
      ]);
      expect(set.issues.map((issue) => issue.file), [
        'fixtures/x.json',
        'notes.txt',
      ]);
      expect(
        set.issues.map((issue) => issue.severity),
        everyElement(DevMockIssueSeverity.info),
      );
      expect(set.toFiles().keys, isNot(contains('README.md')));
    });

    test('should skip the sentinel entry of a generated map', () {
      // Act
      final set = DevMockSet.load({
        DevMockSet.sentinelKey: DevMockSet.sentinelValue,
        'dev_mocks.yaml': 'version: 1',
        'endpoints/a.yaml': okEndpoint,
      });

      // Assert
      expect(set.issues, isEmpty, reason: set.issues.join('\n'));
      expect(set.files.keys, ['dev_mocks.yaml', 'endpoints/a.yaml']);
    });

    test('should ask for a body file outside bodies/ to move there', () {
      // Act
      final set = mockSetOf(
        {
          'a.yaml': '''
request: {method: GET, path: /a}
responses:
  - name: ok
    bodyFile: data/a.json
''',
        },
        extra: {'data/a.json': '{}'},
      );

      // Assert
      expect(set.errors.single.message, contains('not under bodies/'));
    });

    test('should read the same set whatever the map order', () {
      // Arrange
      final files = readMocksFolder('example/mocks');
      final reversed = Map.fromEntries(files.entries.toList().reversed);

      // Act
      final a = DevMockSet.load(files);
      final b = DevMockSet.load(reversed);

      // Assert
      expect(b.toJson(), a.toJson());
    });
  });

  group('DevMockSet.load checks across files', () {
    test('should leave out an endpoint with an error and keep the rest', () {
      // Act
      final set = mockSetOf({
        'bad.yaml': 'request: {method: GET}\nresponses: [{name: ok}]\n',
        'good.yaml': okEndpoint,
      });

      // Assert
      expect(set.errors.single.file, 'endpoints/bad.yaml');
      expect(set.endpoints.single.id, 'good');
    });

    test('should reject a duplicate id', () {
      // Act
      final set = mockSetOf({
        'a.yaml': 'id: same\n$okEndpoint',
        'b.yaml':
            'id: same\nrequest: {method: GET, path: /b}\n'
            'responses: [{name: ok}]\n',
      });

      // Assert
      final issue = set.errors.single;
      expect(issue.file, 'endpoints/b.yaml');
      expect(issue.message, contains('already used by endpoints/a.yaml'));
      expect(set.endpoints, hasLength(1));
    });

    test('should warn about two endpoints for the same route', () {
      // Act
      final set = mockSetOf({'a.yaml': okEndpoint, 'b.yaml': okEndpoint});

      // Assert
      expect(set.hasErrors, isFalse);
      expect(set.issues.single.message, contains('same method and path'));
    });

    test('should check that a body file exists and its templates', () {
      // Act
      final set = mockSetOf(
        {
          'a.yaml': '''
request: {method: GET, path: /a}
responses:
  - name: missing
    bodyFile: bodies/none.json
''',
          'b.yaml': '''
request: {method: GET, path: /b}
responses:
  - name: broken
    bodyFile: bodies/broken.json
''',
        },
        extra: {'bodies/broken.json': '{"a": ["{{fake.nope}}"]}'},
      );

      // Assert
      final errors = set.errors.toList();
      expect(errors, hasLength(2));
      expect(errors[0].file, 'bodies/broken.json');
      expect(errors[0].keyPath, 'a[0]');
      expect(errors[1].file, 'endpoints/a.yaml');
      expect(errors[1].message, contains('does not exist'));
      expect(set.endpoints, isEmpty);
    });

    test('should check fake keys against dev_mocks.yaml', () {
      // Act
      final set = mockSetOf({
        'a.yaml': '''
request: {method: GET, path: /a}
responses: [{name: ok, body: "{{fake.phone}} {{fake.name}}"}]
''',
      }, manifest: 'version: 1\nfake: {name: Shop}\n');

      // Assert
      expect(set.errors.single.message, contains('{{fake.phone}}'));
    });

    test('should check what scenarios force', () {
      // Act
      final set = mockSetOf(
        {'a.yaml': okEndpoint},
        extra: {
          'scenarios/one.yaml': 'force: {aa: ok}\n',
          'scenarios/two.yaml': 'force: {a: missing}\n',
          'scenarios/three.yaml': 'force: {"GET /a": ok}\n',
        },
      );

      // Assert
      final messages = {
        for (final issue in set.errors) issue.file: issue.message,
      };
      expect(messages['scenarios/one.yaml'], contains('Did you mean "a"?'));
      expect(messages['scenarios/two.yaml'], contains('Use one of: ok'));
      expect(set.scenarios.single.id, 'three');
    });

    test('should reject two scenario files with the same id', () {
      // Act
      final set = mockSetOf(
        {},
        extra: {'scenarios/x.yaml': 'name: A\n', 'scenarios/x.json': '{}'},
      );

      // Assert
      expect(set.errors.single.message, contains('also scenarios/x.json'));
    });
  });
}
