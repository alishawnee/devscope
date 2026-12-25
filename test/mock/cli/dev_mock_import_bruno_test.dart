import 'dart:io';

import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_bru_parser.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_bruno_importer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

void main() {
  final collection = '${Directory.current.path}/$cliFixtures/bruno';

  group('DevMockBruParser', () {
    test('should read blocks, dictionaries and lists', () {
      final blocks = DevMockBruParser.blocks('''
meta {
  name: Login
  ~seq: 1
}

vars:secret [
  password,
  ~token
]
''');

      expect(blocks.map((block) => block.name), ['meta', 'vars:secret']);
      expect(DevMockBruParser.dictionary(blocks.first.lines), {
        'name': 'Login',
      });
      expect(DevMockBruParser.list(blocks.last.lines), ['password']);
    });

    test('should read a saved example with nested blocks', () {
      final example = DevMockBruParser.nest(
        DevMockBruParser.outdent(
          '''
  name: Created
  request: {
    url: {{baseUrl}}/v1/orders
    body:json: {
      {"sku": "A"}
    }
  }
  response: {
    status: {
      code: 201
      text: Created
    }
    body: {
      type: json
      content: \'\'\'
        {"id": 1}
      \'\'\'
    }
  }'''
              .split('\n'),
        ),
      );

      expect(example['name'], 'Created');
      final request = example['request']! as Map<String, Object>;
      expect(request['url'], '{{baseUrl}}/v1/orders');
      expect(request['body:json'], '{"sku": "A"}');
      final response = example['response']! as Map<String, Object>;
      expect((response['status']! as Map<String, Object>)['code'], '201');
      expect(
        (response['body']! as Map<String, Object>)['content'],
        '{"id": 1}',
      );
    });
  });

  group('DevMockBrunoImporter', () {
    test('should read the reference folder only, by default', () {
      // Act
      final batch = DevMockBrunoImporter(Directory(collection)).read();

      // Assert
      final keys = batch.endpoints.map((endpoint) => endpoint.key).toList();
      expect(keys, [
        'POST /{apiVersion}/auth/login',
        'GET /{apiVersion}/orders/{id}',
      ]);
      expect(batch.endpoints.first.idHint, 'auth.login');
      expect(batch.endpoints.last.idHint, 'orders.get_order');
      expect(batch.endpoints.first.responses.map((response) => response.name), [
        'Success',
        'Wrong password',
      ]);
      expect(batch.endpoints.first.responses.last.status, 401);
      expect(batch.notes.join('\n'), contains('without saved examples'));
      expect(batch.notes.join('\n'), contains('outside the reference folder'));
    });

    test('should substitute the --env variables', () {
      final batch = DevMockBrunoImporter(
        Directory(collection),
        environment: 'local',
      ).read();

      expect(batch.endpoints.map((endpoint) => endpoint.key), [
        'POST /v1/auth/login',
        'GET /v1/orders/{id}',
      ]);
      final body = batch.endpoints.first.responses.first.body! as Map;
      expect(body['next'], 'http://localhost:3000/home');
    });

    test('should read every folder with all', () {
      final batch = DevMockBrunoImporter(
        Directory(collection),
        all: true,
      ).read();

      expect(
        batch.endpoints.map((endpoint) => endpoint.key),
        contains('GET /ping'),
      );
      final ping = batch.endpoints.singleWhere((e) => e.key == 'GET /ping');
      expect(ping.responses.single.body, 'pong');
    });

    test('should fail on an unknown environment or folder', () {
      expect(
        () => DevMockBrunoImporter(
          Directory(collection),
          environment: 'prod',
        ).read(),
        throwsA(isA<Exception>()),
      );
      expect(
        () =>
            DevMockBrunoImporter(Directory(collection), folder: 'Nope').read(),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('mock import bruno', () {
    late Directory app;

    setUp(() => app = tempFolder('bruno'));
    tearDown(() => app.deleteSync(recursive: true));

    File appFile(String path) => File('${app.path}/$path');

    test('should write endpoints with fake data in place of real', () async {
      // Act
      final run = await runMock([
        'import',
        'bruno',
        collection,
        '--env',
        'local',
      ], root: app);

      // Assert
      expect(run.code, 0, reason: '${run.out}\n${run.err}');
      expect(run.out, contains('wrote mocks/dev_mocks.yaml'));
      expect(run.out, contains('created mocks/endpoints/auth/login.yaml'));
      expect(
        run.out,
        contains('created mocks/endpoints/orders/get_order.yaml'),
      );

      final login = appFile(
        'mocks/endpoints/auth/login.yaml',
      ).readAsStringSync();
      expect(login, startsWith('# Imported from bruno'));
      expect(login, contains('TODO: add `when:`'));
      final endpoint = DevMockParser.endpoint(
        login,
        file: 'endpoints/auth/login.yaml',
      ).value!;
      expect(endpoint.request.path, '/v1/auth/login');
      expect(endpoint.responses.map((r) => r.name), [
        'success',
        'wrong_password',
      ]);
      final success = endpoint.response('success')!;
      final body = success.body! as Map;
      expect(body['token'], 'test-token');
      final user = body['user'] as Map;
      expect(user['phone'], '964-7700000001');
      expect(user['email'], 'user@example.com');
      expect(user['name'], 'Layla');
      // The cookie is a secret, the content type a default.
      expect(success.headers, {'X-Trace': 'abc'});

      // The real values are nowhere: not in files, not in the output.
      for (final text in [
        run.out,
        run.err,
        ...filesIn(Directory('${app.path}/mocks')).values,
      ]) {
        expect(text, isNot(contains('+9647814926305')));
        expect(text, isNot(contains('layla.hassan')));
        expect(text, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
        expect(text, isNot(contains('s3cr3tSessi0nValue')));
      }
      // Each replacement is reported by file and path, with its kind.
      expect(
        run.out,
        contains(
          'endpoints/auth/login.yaml:responses[success].body.user.phone → '
          'phone',
        ),
      );
      expect(run.out, contains('responses[success].body.token → token'));
      expect(run.out, contains('responses[success].headers.Set-Cookie'));
      expect(
        appFile('mocks/.generated/import_bruno.txt').readAsStringSync(),
        contains('Source: $collection'),
      );
    });

    test(
      'should ask for when only on an endpoint with several responses',
      () async {
        // Arrange
        final arguments = ['import', 'bruno', collection, '--env', 'local'];

        // Act
        final run = await runMock(arguments, root: app);

        // Assert
        expect(run.code, 0, reason: '${run.out}\n${run.err}');
        final login = appFile(
          'mocks/endpoints/auth/login.yaml',
        ).readAsStringSync();
        final getOrder = appFile(
          'mocks/endpoints/orders/get_order.yaml',
        ).readAsStringSync();
        expect(login, contains('TODO: add `when:`'));
        expect(getOrder, startsWith('# Imported from bruno'));
        expect(getOrder, isNot(contains('TODO: add `when:`')));
      },
    );

    test('should escape variables that are not mock templates', () async {
      final run = await runMock(['import', 'bruno', collection], root: app);

      expect(run.code, 0, reason: run.err);
      final login = DevMockParser.endpoint(
        File('${app.path}/mocks/endpoints/auth/login.yaml').readAsStringSync(),
        file: 'endpoints/auth/login.yaml',
      ).value!;
      final body = login.response('success')!.body! as Map;
      expect(body['next'], r'\{{baseUrl}}/home');
    });
  });
}
