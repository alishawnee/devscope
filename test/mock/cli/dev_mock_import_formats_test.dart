import 'dart:convert';
import 'dart:io';

import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_har_importer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_import_writer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_openapi_importer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_postman_importer.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

void main() {
  final fixtures = '${Directory.current.path}/$cliFixtures';
  final postman = '$fixtures/postman/fake_shop.postman_collection.json';
  final openapi = '$fixtures/openapi/fake_shop.yaml';
  final har = '$fixtures/har/fake_shop.har';

  late Directory app;

  setUp(() => app = tempFolder('formats'));
  tearDown(() => app.deleteSync(recursive: true));

  DevMockEndpoint endpointAt(String path) => DevMockParser.endpoint(
    File('${app.path}/mocks/$path').readAsStringSync(),
    file: path,
  ).value!;

  group('DevMockImportPaths', () {
    test('should turn URLs into mock paths', () {
      expect(
        DevMockImportPaths.pathOf('{{baseUrl}}/v1/users/:id?x=1'),
        '/v1/users/{id}',
      );
      expect(
        DevMockImportPaths.pathOf(
          '{{host}}/v1/{{kind}}/x',
          variables: {'host': 'https://api.test/api', 'kind': 'shops'},
        ),
        '/api/v1/shops/x',
      );
      expect(
        DevMockImportPaths.pathOf('https://a.test/b/{order-id}'),
        '/b/{order_id}',
      );
      expect(
        DevMockImportPaths.generalize(
          '/v1/orders/42/items/'
          '0b8e4c1e-1f2a-4c3d-9e8f-1234567890ab',
        ),
        '/v1/orders/{id}/items/{id2}',
      );
      expect(DevMockImportPaths.slug('getUserById'), 'get_user_by_id');
      expect(DevMockImportPaths.slug('200 OK - Success!'), '200_ok_success');
    });
  });

  group('postman', () {
    for (final (url, path, pathPattern) in [
      ('/users/:id/orders/:id', '/users/{id}/orders/{id2}', null),
      ('/my files/a', '/my%20files/a', null),
      ('/files/{{name}}.json', null, r'/files/(?<name>[^/]+)\.json'),
      ('/a/{{x}}-{{x}}', null, '/a/(?<x>[^/]+)-(?<x2>[^/]+)'),
    ]) {
      test('should write a path the mocks can read for $url', () async {
        // Arrange
        File('${app.path}/shop.json').writeAsStringSync(
          jsonEncode({
            'info': {
              'schema': 'https://schema.getpostman.com/json/collection/v2.1.0/',
            },
            'item': [
              {
                'name': 'call 0770 123 4567',
                'request': {'method': 'GET', 'url': 'https://api.test$url'},
                'response': [
                  {'name': 'ok', 'code': 200, 'body': '{"a": 1}'},
                ],
              },
            ],
          }),
        );
        final command = ['import', 'postman', '${app.path}/shop.json'];

        // Act
        final run = await runMock(command, root: app);
        final again = await runMock(command, root: app);

        // Assert
        expect(run.code, 0, reason: run.err);
        expect(again.code, 0, reason: again.err);
        expect(again.out, contains('Left out 1 duplicate'));
        final endpoint = DevMockFolder(
          Directory('${app.path}/mocks'),
        ).load().endpoints.single;
        expect(endpoint.request.path, path);
        expect(endpoint.request.pathPattern, pathPattern);
        expect(endpoint.id, isNot(contains('4567')));
      });
    }

    test('should read requests with saved responses', () {
      final batch = DevMockPostmanImporter(File(postman)).read();

      expect(batch.endpoints.map((endpoint) => endpoint.key), [
        'GET /v1/products/{id}',
        'POST /v1/orders',
      ]);
      expect(batch.endpoints.first.idHint, 'products.get_product');
      expect(
        batch.endpoints.first.responses.map((response) => response.status),
        [200, 404],
      );
      expect(batch.notes.single, contains('without saved responses'));
    });

    test('should import with privacy replacements and escapes', () async {
      final run = await runMock(['import', 'postman', postman], root: app);

      expect(run.code, 0, reason: '${run.out}\n${run.err}');
      final product = endpointAt('endpoints/products/get_product.yaml');
      expect(product.responses.map((r) => r.name), ['found', 'missing']);
      expect(product.response('found')!.headers, {'X-Request-Id': 'req-1'});
      final order = endpointAt('endpoints/orders/create_order.yaml');
      final body = order.response('created')!.body! as Map;
      expect(body['contact'], 'user@example.com');
      expect(body['trace'], r'\{{$guid}}');
      expect(run.out, isNot(contains('omar.k@')));
      expect(run.out, contains('responses[created].body.contact → email'));
    });
  });

  group('openapi', () {
    test('should read examples, refs and schemas', () {
      final batch = DevMockOpenApiImporter(File(openapi)).read();

      final product = batch.endpoints.first;
      expect(product.key, 'GET /v1/products/{productId}');
      expect(product.idHint, 'products.get_product');
      expect(product.responses.map((response) => response.name), [
        'ok_in_stock',
        'ok_sold_out',
        'not_found',
      ]);
      expect(product.responses[1].body, {
        'id': 7,
        'name': 'Fake lamp',
        'stock': 0,
      });
      expect(product.responses.last.body, {'code': 'string'});

      final order = batch.endpoints.last;
      expect(order.key, 'POST /v1/orders');
      expect(order.responses.single.status, 201);
      expect(order.responses.single.body, {
        'id': 0,
        'status': 'pending',
        'createdAt': '2026-01-01T00:00:00Z',
        'items': [
          {'sku': 'string', 'quantity': 0},
        ],
      });
      expect(batch.notes.join(), contains('basePath: /api'));
    });

    test('should write valid mocks', () async {
      final run = await runMock(['import', 'openapi', openapi], root: app);

      expect(run.code, 0, reason: '${run.out}\n${run.err}');
      expect(
        endpointAt(
          'endpoints/orders/create_order.yaml',
        ).responses.single.status,
        201,
      );
    });

    test('should read allOf of a single value and next to properties', () {
      final file = File('${app.path}/api.yaml')
        ..writeAsStringSync('''
openapi: 3.0.0
paths:
  /v1/order:
    get:
      responses:
        '200':
          content:
            application/json:
              schema:
                type: object
                properties:
                  status:
                    description: Where the order is
                    allOf: [{\$ref: '#/components/schemas/Status'}]
                  owner:
                    allOf: [{\$ref: '#/components/schemas/Base'}]
                    properties: {name: {type: string}}
components:
  schemas:
    Status: {type: string, enum: [paid, open]}
    Base: {type: object, properties: {id: {type: integer}}}
''');

      final batch = DevMockOpenApiImporter(file).read();

      expect(batch.endpoints.single.responses.single.body, {
        'status': 'paid',
        'owner': {'id': 0, 'name': 'string'},
      });
    });

    test('should sample deep schemas, const, and schemas inside '
        'themselves', () {
      final schemas = [
        for (var i = 0; i < 12; i++)
          '    S$i: {type: object, properties: '
              "{next: {\$ref: '#/components/schemas/S${i + 1}'}}}",
      ].join('\n');
      final file = File('${app.path}/deep.yaml')
        ..writeAsStringSync('''
openapi: 3.1.0
paths:
  /v1/deep:
    get:
      responses:
        '200':
          content:
            application/json:
              schema: {\$ref: '#/components/schemas/S0'}
components:
  schemas:
$schemas
    S12:
      type: object
      properties:
        kind: {const: order}
        parent: {\$ref: '#/components/schemas/S12'}
''');

      Object? body = DevMockOpenApiImporter(
        file,
      ).read().endpoints.single.responses.single.body;
      for (var i = 0; i < 12; i++) {
        body = (body! as Map)['next'];
      }

      expect(body, {'kind': 'order', 'parent': null});
    });

    test('should end on schemas that share others many times over', () {
      final schemas = [
        for (var i = 0; i < 30; i++)
          '    S$i: {type: object, properties: '
              "{a: {\$ref: '#/components/schemas/S${i + 1}'}, "
              "b: {\$ref: '#/components/schemas/S${i + 1}'}}}",
      ].join('\n');
      final file = File('${app.path}/wide.yaml')
        ..writeAsStringSync('''
openapi: 3.0.0
paths:
  /v1/wide:
    get:
      responses:
        '200':
          content:
            application/json:
              schema: {\$ref: '#/components/schemas/S0'}
components:
  schemas:
$schemas
    S30: {type: string}
''');

      final batch = DevMockOpenApiImporter(file).read();

      expect(
        batch.endpoints.single.responses.single.body,
        isA<Map<Object?, Object?>>(),
      );
    });

    test('should write a text example of a JSON body as a JSON string', () {
      final file = File('${app.path}/text.yaml')
        ..writeAsStringSync('''
openapi: 3.0.0
paths:
  /v1/a:
    get:
      responses:
        '200':
          content: {application/json: {example: done}}
  /v1/b:
    get:
      responses:
        '200':
          content: {application/json: {example: '{"a": 1}'}}
  /v1/c:
    get:
      responses:
        '200':
          content: {text/plain: {example: done}}
''');

      final batch = DevMockOpenApiImporter(file).read();

      expect(
        batch.endpoints.map((endpoint) => endpoint.responses.single.body),
        ['"done"', '{"a": 1}', 'done'],
      );
    });

    test('should follow encoded and list refs and report missing ones', () {
      // Arrange
      final file = File('${app.path}/refs.json')
        ..writeAsStringSync(r'''
{"openapi": "3.0.0",
 "paths": {
  "/users/{id}": {"get": {"responses": {"200": {"content": {
    "application/json": {"schema": {"type": "string", "example": "sara"}}}}}}},
  "/path": {"get": {"responses": {"200": {"content": {"application/json": {
    "schema": {"$ref": "#/paths/~1users~1%7Bid%7D/get/responses/200/content/application~1json/schema"}}}}}}},
  "/name": {"get": {"responses": {"200": {"content": {"application/json": {
    "schema": {"$ref": "#/components/schemas/Card%20Type"}}}}}}},
  "/list": {"get": {"responses": {"200": {"content": {"application/json": {
    "schema": {"$ref": "#/components/schemas/Any/oneOf/1"}}}}}}},
  "/missing": {"get": {"responses": {"200": {"content": {"application/json": {
    "schema": {"$ref": "#/components/schemas/100%"}}}}}}},
  "/file": {"get": {"responses": {"200": {"content": {"application/json": {
    "schema": {"$ref": "other.yaml#/Card"}}}}}}}},
 "components": {"schemas": {
  "Card Type": {"type": "string", "example": "visa"},
  "Any": {"oneOf": [{"type": "integer"}, {"type": "boolean"}]}}}}
''');

      // Act
      final batch = DevMockOpenApiImporter(file).read();

      // Assert
      final bodies = {
        for (final endpoint in batch.endpoints)
          endpoint.path: endpoint.responses.single.body,
      };
      expect(bodies['/path'], bodies['/users/{id}']);
      expect('${bodies['/name']}', contains('visa'));
      expect(bodies['/list'], isFalse);
      final notes = batch.notes.join('\n');
      expect(notes, contains('#/components/schemas/100%'));
      expect(notes, contains('other.yaml#/Card'));
      expect(notes, isNot(contains('Card%20Type')));
    });

    test('should refuse Swagger 2', () async {
      final file = File('${app.path}/swagger.yaml')
        ..writeAsStringSync('swagger: "2.0"\npaths: {}\n');

      final run = await runMock(['import', 'openapi', file.path], root: app);

      expect(run.code, 1);
      expect(run.err, contains('Swagger 2'));
    });
  });

  group('har', () {
    for (final host in [
      'api.example.com',
      'API.Example.com',
      'api.example.com:8443',
    ]) {
      test('should read the calls to --host $host', () {
        // Arrange
        final file = File('${app.path}/host.har')
          ..writeAsStringSync('''
{"log": {"entries": [
  {"request": {"method": "GET", "url": "https://api.example.com:8443/v1/a"},
   "response": {"status": 200, "headers": [], "content": {}}},
  {"request": {"method": "GET", "url": "https://other.example.com/v1/b"},
   "response": {"status": 200, "headers": [], "content": {}}}
]}}
''');

        // Act
        final batch = DevMockHarImporter(file, host: host).read();

        // Assert
        expect([for (final e in batch.endpoints) e.path], ['/v1/a']);
      });
    }

    test('should generalize ids and leave out assets', () {
      final batch = DevMockHarImporter(File(har)).read();

      expect(batch.endpoints.map((endpoint) => endpoint.key), [
        'GET /v1/orders/{id}',
        'POST /v1/auth/otp',
      ]);
      expect(batch.endpoints.first.responses, hasLength(3));
      expect(batch.notes.join('\n'), contains('1 images'));
      expect(
        DevMockHarImporter(
          File(har),
          keepIds: true,
        ).read().endpoints.map((endpoint) => endpoint.key),
        contains('GET /v1/orders/1001'),
      );
    });

    test('should write no secret of a text body or a token header', () async {
      // Arrange
      const secret = 'a8F3kd92LmQ0zXv7Bn4Tq1Wy';
      Map<String, Object?> entry(String path, String type, String text) => {
        'request': {'method': 'GET', 'url': 'https://a.io/$path'},
        'response': {
          'status': 200,
          'headers': [
            for (final name in ['X-Auth', 'Authentication'])
              {'name': name, 'value': secret},
          ],
          'content': {'mimeType': type, 'text': text},
        },
      };
      File('${app.path}/text.har').writeAsStringSync(
        jsonEncode({
          'log': {
            'entries': [
              entry(
                'xml',
                'application/xml',
                '<r><id>7</id><token>$secret</token></r>',
              ),
              entry('form', 'text/plain', 'access_token=$secret&id=7'),
            ],
          },
        }),
      );

      // Act
      await runMock(['import', 'har', 'text.har'], root: app);

      // Assert
      final written = [
        for (final name in ['xml', 'form'])
          File('${app.path}/mocks/endpoints/$name/get.yaml').readAsStringSync(),
      ].join();
      expect(written, isNot(contains(secret)));
      expect(written, contains('<id>7</id>'));
      expect(written, contains('id=7'));
    });

    test('should add to the endpoint that answers the same calls', () async {
      // Arrange
      Directory('${app.path}/mocks/endpoints').createSync(recursive: true);
      File(
        '${app.path}/mocks/dev_mocks.yaml',
      ).writeAsStringSync('version: 1\n');
      final mine = File('${app.path}/mocks/endpoints/order.yaml')
        ..writeAsStringSync(
          'request:\n  method: GET\n  path: "/v1/orders/{orderId}"\n'
          'responses:\n  - name: ok\n    body: {mine: true}\n',
        );
      File('${app.path}/orders.har').writeAsStringSync(
        jsonEncode({
          'log': {
            'entries': [
              for (final host in ['a.io', 'b.io'])
                {
                  'request': {
                    'method': 'GET',
                    'url': 'https://$host/v1/orders/12',
                  },
                  'response': {
                    'status': 404,
                    'content': {
                      'mimeType': 'application/json',
                      'text': '{"error": "none"}',
                    },
                  },
                },
            ],
          },
        }),
      );

      // Act
      final run = await runMock(['import', 'har', 'orders.har'], root: app);

      // Assert
      expect(run.code, 0, reason: run.err);
      expect(run.out, contains('updated mocks/endpoints/order.yaml'));
      expect(run.out, contains('answered by a.io and b.io'));
      expect(mine.readAsStringSync(), contains('name: not_found'));
      expect(Directory('${app.path}/mocks/endpoints').listSync(), hasLength(1));
    });

    test('should import a file kept as one long word quickly', () async {
      // Arrange
      final file = 'sig:${'a1B2c3D4' * 4000}';
      File('${app.path}/long.har').writeAsStringSync(
        jsonEncode({
          'log': {
            'version': '1.2',
            'entries': [
              {
                'request': {'method': 'GET', 'url': 'https://a.test/x'},
                'response': {
                  'status': 200,
                  'content': {
                    'mimeType': 'application/json',
                    'text': jsonEncode({'file': file, 'to': 'real@gmail.com'}),
                  },
                },
              },
            ],
          },
        }),
      );
      final watch = Stopwatch()..start();

      // Act
      final run = await runMock([
        'import',
        'har',
        '${app.path}/long.har',
      ], root: app);

      // Assert
      expect(run.code, 0, reason: run.err);
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
      final written = filesIn(Directory('${app.path}/mocks')).values.join();
      expect(written, contains(file));
      expect(written, isNot(contains('real@gmail.com')));
    });

    test('should keep the quotes of a JSON string body', () {
      final file = File('${app.path}/text.har')
        ..writeAsStringSync(
          jsonEncode({
            'log': {
              'entries': [
                for (final (path, text) in [
                  ('a', '"done"'),
                  ('b', 'true'),
                  ('c', 'not json'),
                ])
                  {
                    'request': {'method': 'GET', 'url': 'https://h.io/$path'},
                    'response': {
                      'status': 200,
                      'headers': <Object>[],
                      'content': {'mimeType': 'application/json', 'text': text},
                    },
                  },
              ],
            },
          }),
        );

      final batch = DevMockHarImporter(file).read();

      expect(
        batch.endpoints.map((endpoint) => endpoint.responses.single.body),
        ['"done"', true, 'not json'],
      );
    });

    test('should keep one of identical responses and mask phones', () async {
      final run = await runMock(['import', 'har', har], root: app);

      expect(run.code, 0, reason: '${run.out}\n${run.err}');
      final orders = endpointAt('endpoints/v1/orders/id/get.yaml');
      expect(orders.responses.map((r) => r.name), ['ok', 'ok_2']);
      expect(run.out, contains('Left out 1 duplicate responses'));
      final otp = endpointAt('endpoints/v1/auth/otp/post.yaml');
      final body = otp.responses.single.body! as Map;
      expect(body['phone'], '964-7700000001');
      expect(run.out, isNot(contains('07814926305')));
    });
  });

  group('merging', () {
    test('should add nothing when the same import runs again', () async {
      await runMock(['import', 'har', har], root: app);
      final before = filesIn(Directory('${app.path}/mocks/endpoints'));

      final again = await runMock(['import', 'har', har], root: app);

      expect(again.code, 0);
      expect(
        again.out,
        contains('same    mocks/endpoints/v1/orders/id/get.yaml'),
      );
      expect(again.out, contains('0 responses written'));
      expect(filesIn(Directory('${app.path}/mocks/endpoints')), before);
    });

    test('should keep an edited response unless --force', () async {
      // Arrange: the developer edited the imported "ok" and added a note.
      await runMock(['import', 'har', har], root: app);
      final file = File('${app.path}/mocks/endpoints/v1/orders/id/get.yaml');
      file.writeAsStringSync('''
# Orders: edited by hand.
id: v1.orders.id.get
request: {method: GET, path: "/v1/orders/{id}"}
responses:
  - name: ok
    body: {id: 1, status: edited}
''');

      // Act
      final kept = await runMock(['import', 'har', har], root: app);

      // Assert: the edit stays; the other answer is added beside it.
      expect(kept.code, 0, reason: kept.err);
      expect(kept.out, contains('responses[ok] (differs from the import'));
      var endpoint = endpointAt('endpoints/v1/orders/id/get.yaml');
      expect(endpoint.response('ok')!.body, {'id': 1, 'status': 'edited'});
      expect(endpoint.responses.map((r) => r.name), ['ok', 'ok_2']);
      expect(file.readAsStringSync(), startsWith('# Orders: edited by hand.'));

      final forced = await runMock([
        'import',
        'har',
        har,
        '--force',
      ], root: app);
      expect(forced.code, 0, reason: forced.err);
      endpoint = endpointAt('endpoints/v1/orders/id/get.yaml');
      expect(endpoint.response('ok')!.body, {'id': 1001, 'status': 'paid'});
    });

    test('should exit 64 for options of another format', () async {
      final run = await runMock(['import', 'har', har, '--all'], root: app);

      expect(run.code, 64);
      expect(run.err, contains('--all is for bruno imports only'));
    });

    test('should exit 1 for a missing source', () async {
      final run = await runMock([
        'import',
        'postman',
        '${app.path}/missing.json',
      ], root: app);

      expect(run.code, 1);
      expect(run.err, contains('No collection file'));
    });
  });

  group('privacy', () {
    DevMockImportReport importOne({
      required String path,
      required Object? body,
      String? description,
      Map<String, String> environment = const {},
    }) =>
        DevMockImportWriter(
          folder: DevMockFolder(Directory('${app.path}/mocks')),
          force: false,
          now: cliTestNow,
        ).write(
          DevMockImportBatch(
            format: 'test',
            source: 'test',
            environment: environment,
            endpoints: [
              DevMockImportedEndpoint(
                method: 'GET',
                path: path,
                idHint: DevMockImportPaths.idForRoute('GET', path),
                description: description,
                source: 'GET $path',
                responses: [
                  DevMockImportedResponse(
                    name: 'ok',
                    status: 200,
                    body: body,
                    description: description,
                  ),
                ],
              ),
            ],
          ),
        );

    String everything() =>
        filesIn(Directory('${app.path}/mocks')).values.join();

    test('should never write imported text as a live template', () {
      importOne(
        path: '/v1/echo',
        body: {'echo': '{{request.headers.authorization}}', 'ref': '{{uuid}}'},
      );

      final body =
          endpointAt('endpoints/v1/echo/get.yaml').response('ok')!.body! as Map;
      expect(body['echo'], r'\{{request.headers.authorization}}');
      expect(body['ref'], r'\{{uuid}}');
    });

    test('should mask keys, descriptions and kept path ids', () {
      final report = importOne(
        path: '/v1/users/07812345678',
        description: 'Layla 07812345678 layla.hassan@corp.io',
        body: {
          'layla.hassan@corp.io': {'role': 'admin'},
        },
      );

      final text = everything();
      expect(text, isNot(contains('07812345678')));
      expect(text, isNot(contains('layla.hassan')));
      expect(report.replacements, isNotEmpty);
      final endpoint = endpointAt('endpoints/v1/users/value/get.yaml');
      expect(endpoint.request.path, '/v1/users/{value}');
    });

    test('should replace environment values wherever they are', () {
      final report = importOne(
        path: '/v1/me',
        body: {'echo': 'abc-s3cret-value', 'note': 'short'},
        environment: {'sessionToken': 'abc-s3cret-value', 'v': 'short'},
      );

      final body =
          endpointAt('endpoints/v1/me/get.yaml').response('ok')!.body! as Map;
      expect(body['echo'], 'test-session-token');
      expect(body['note'], 'short');
      expect(everything(), isNot(contains('abc-s3cret-value')));
      expect(
        report.replacements.map((r) => r.kind),
        contains(DevMockPrivacyKind.secretValue),
      );
    });
  });
}
