import 'dart:convert';
import 'dart:io';

import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_wiremock_importer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_wiremock_patterns.dart';
import 'package:flutter_test/flutter_test.dart';

import '../core/mock_test_helpers.dart';
import 'dev_mock_cli_test_helpers.dart';

void main() {
  final fixture = '${Directory.current.path}/$cliFixtures/wiremock';

  late Directory app;

  setUp(() => app = tempFolder('wiremock'));
  tearDown(() => app.deleteSync(recursive: true));

  DevMockSet imported() => DevMockFolder(Directory('${app.path}/mocks')).load();

  /// Imports [stubs] as one mappings file and returns an engine over them.
  Future<DevMockEngine> engineOf(List<Map<String, Object?>> stubs) async {
    File(
      '${app.path}/stubs.json',
    ).writeAsStringSync(jsonEncode({'mappings': stubs}));
    final run = await runMock(['import', 'wiremock', 'stubs.json'], root: app);
    expect(run.code, 0, reason: '${run.out}\n${run.err}');
    return testEngine(imported());
  }

  group('import wiremock', () {
    late MockRun run;
    late DevMockEngine engine;

    setUp(() async {
      run = await runMock(['import', 'wiremock', fixture], root: app);
      expect(run.code, 0, reason: '${run.out}\n${run.err}');
      engine = testEngine(imported());
    });
    tearDown(() => engine.dispose());

    test('should answer by priority and conditions', () {
      DevMockResult call(Map<String, String> headers, Object body) =>
          engine.handle(
            DevMockRequest(
              method: 'POST',
              path: '/v1/auth/otp',
              headers: {'Content-Type': 'application/json', ...headers},
              body: body,
            ),
          )!;
      const signedIn = {'Authorization': 'Bearer x', 'X-App': 'SHOP'};
      const good = {
        'otp': '000000',
        'device': {'os': 'ios', 'model': 'x'},
      };

      final ok = call(signedIn, good);
      expect(ok.status, 200);
      expect(ok.delay, const Duration(milliseconds: 250));
      expect(call(signedIn, {...good, 'otp': '1'}).status, 401);
      expect(call({'X-App': 'shop'}, good).status, 401);
    });

    test('should keep secrets, personal data and live templates out', () {
      final all = filesIn(Directory('${app.path}/mocks')).values.join('\n');

      for (final text in [all, run.out]) {
        expect(text, isNot(contains('abc123def456')));
        expect(text, isNot(contains('omar.k@')));
        expect(text, isNot(contains('sid=1')));
      }
      final ok = imported().endpoints
          .firstWhere((e) => e.request.path == '/v1/auth/otp')
          .response('ok')!;
      expect((ok.body! as Map)['email'], 'user@example.com');
      expect((ok.body! as Map)['trace'], r"\{{randomValue type='UUID'}}");
      expect(run.out, contains('1 responses hold `{{…}}`'));
    });

    test('should turn scenarios into state', () {
      Object? order() => engine.handle(get('/v1/orders/7'))!.json;

      expect(order(), {'status': 'pending'});
      expect(engine.handle(postJson('/v1/orders/7/pay', {}))!.status, 202);
      expect(order(), {'status': 'paid', 'total': 10});
      expect(engine.handle(get('/v1/orders/999'))!.status, 404);
      engine.resetState();
      expect(order(), {'status': 'pending'});
    });

    test('should answer the newest stub first, and loose ones last', () {
      expect(
        engine.handle(get('/v1/search?lang=ar&q=lamp'))!.responseName,
        'arabic_lamp',
      );
      expect(engine.handle(get('/v1/search'))!.responseName, 'all');
      expect(run.out, contains('customMatcher'));
    });

    test('should read patterns and faults', () {
      expect(engine.handle(get('/static/readme.txt'))!.body, 'file');
      expect(engine.handle(get('/static/readme.pdf')), isNull);
      expect(
        engine.handle(get('/v1/down'))!.fault,
        DevMockFault.connectionReset,
      );
    });

    test('should leave out proxies and catch-all stubs with a note', () {
      expect(engine.handle(get('/v1/live')), isNull);
      expect(engine.handle(get('/anything')), isNull);
      expect(run.out, contains('it is a proxy'));
      expect(run.out, contains('answers every path'));
    });

    test('should change nothing the second time', () async {
      final before = filesIn(Directory('${app.path}/mocks/endpoints'));
      final again = await runMock(['import', 'wiremock', fixture], root: app);

      expect(again.code, 0, reason: again.err);
      expect(again.out, contains(' 0 responses written'));
      expect(filesIn(Directory('${app.path}/mocks/endpoints')), before);
    });
  });

  group('sources', () {
    const stub = {
      'request': {'method': 'GET', 'urlPath': '/a'},
      'response': {'status': 201},
    };

    test('should read one stub, and the admin API newest first', () {
      final single = File('${app.path}/one.json')
        ..writeAsStringSync(jsonEncode(stub));
      expect(
        DevMockWireMockImporter(
          single.path,
        ).read().endpoints.single.responses.single.status,
        201,
      );

      final admin = File('${app.path}/admin.json')
        ..writeAsStringSync(
          jsonEncode({
            'mappings': [
              stub,
              {
                ...stub,
                'response': {'status': 500},
              },
            ],
            'meta': {'total': 2},
          }),
        );
      expect(
        DevMockWireMockImporter(
          admin.path,
        ).read().endpoints.single.responses.map((r) => r.status),
        [201, 500],
      );
    });

    test('should never read a body outside __files', () {
      File('${app.path}/secret.txt').writeAsStringSync('secret');
      Directory('${app.path}/wm/mappings').createSync(recursive: true);
      Directory('${app.path}/wm/__files').createSync();
      File('${app.path}/wm/mappings/a.json').writeAsStringSync(
        jsonEncode({
          ...stub,
          'response': {'bodyFileName': '../../secret.txt'},
        }),
      );
      final batch = DevMockWireMockImporter('${app.path}/wm').read();

      expect(batch.endpoints.single.responses.single.body, isNull);
      expect(batch.notes.single, contains('not in __files'));
    });

    test('should keep numbers of recorded names out', () async {
      Directory('${app.path}/wm').createSync();
      File('${app.path}/wm/users_9647701234567.json').writeAsStringSync(
        jsonEncode({
          'name': 'users_9647701234567',
          'request': {
            'method': 'GET',
            'urlPath': '/users/9647701234567',
            'customMatcher': {'name': 'x'},
          },
          'response': {'status': 200},
        }),
      );
      final run = await runMock(['import', 'wiremock', 'wm'], root: app);

      expect(run.code, 0, reason: run.err);
      final files = filesIn(Directory('${app.path}/mocks'));
      expect(
        [run.out, ...files.keys, ...files.values].join('\n'),
        isNot(contains('7701234567')),
      );
    });

    test('should explain what cannot be imported', () async {
      final missing = await runMock([
        'import',
        'wiremock',
        'nowhere',
      ], root: app);
      expect(missing.code, 1);
      expect(missing.err, contains('No WireMock file or folder'));

      File('${app.path}/bad.json').writeAsStringSync('{');
      final bad = await runMock(['import', 'wiremock', 'bad.json'], root: app);
      expect(bad.code, 1);
      expect(bad.err, contains('not valid JSON'));

      Directory('${app.path}/out').createSync();
      File('${app.path}/out/dev_export.json').writeAsStringSync('{}');
      final own = await runMock(['import', 'wiremock', 'out'], root: app);
      expect(own.code, 1);
      expect(own.err, contains('mock export wiremock'));

      Directory('${app.path}/out/mappings').createSync();
      final inside = await runMock([
        'import',
        'wiremock',
        'out/mappings',
      ], root: app);
      expect(inside.code, 1);
      expect(inside.err, contains('mock export wiremock'));
    });
  });

  group('ANY stubs', () {
    test('should follow priority beside stubs of one method', () async {
      Map<String, Object?> stub(String method, int status, int priority) => {
        'priority': priority,
        'request': {'method': method, 'urlPath': '/x'},
        'response': {'status': status},
      };
      final fallback = await engineOf([
        stub('GET', 200, 1),
        stub('ANY', 405, 9),
      ]);
      expect(fallback.handle(get('/x'))!.status, 200);
      expect(fallback.handle(postJson('/x', {}))!.status, 405);
      fallback.dispose();

      Directory('${app.path}/mocks').deleteSync(recursive: true);
      final down = await engineOf([stub('GET', 200, 9), stub('ANY', 503, 1)]);
      expect(down.handle(get('/x'))!.status, 503);
      down.dispose();
    });
  });

  group('routes and states', () {
    test('should keep priority when parameter names differ', () async {
      final engine = await engineOf([
        {
          'request': {'method': 'GET', 'urlPathTemplate': '/x/{id}'},
          'response': {'status': 200},
        },
        {
          'priority': 1,
          'request': {
            'method': 'GET',
            'urlPathTemplate': '/x/{key}',
            'pathParameters': {
              'key': {'equalTo': '0'},
            },
          },
          'response': {'status': 404},
        },
      ]);

      expect(engine.mockSet.endpoints, hasLength(1));
      expect(engine.handle(get('/x/0'))!.status, 404);
      expect(engine.handle(get('/x/1'))!.status, 200);
      engine.dispose();
    });

    test('should answer a path with escaped characters', () async {
      final engine = await engineOf([
        {
          'request': {'method': 'GET', 'urlPathTemplate': '/a%20b/{id}'},
          'response': {'status': 200},
        },
      ]);

      expect(engine.handle(get('/a%20b/7'))!.pathParams, {'id': '7'});
      engine.dispose();
    });

    test('should keep scenarios with Arabic names apart', () async {
      Map<String, Object?> stub(String path, String scenario) => {
        'scenarioName': scenario,
        'requiredScenarioState': 'Started',
        'newScenarioState': 'done',
        'request': {'method': 'GET', 'urlPath': path},
        'response': {'status': 200},
      };
      final engine = await engineOf([
        stub('/pay', 'الدفع'),
        stub('/login', 'الدخول'),
      ]);

      expect(engine.handle(get('/pay')), isNotNull);
      expect(engine.handle(get('/pay')), isNull);
      expect(engine.handle(get('/login')), isNotNull);
      engine.dispose();
    });
  });

  group('merging and fakes', () {
    Map<String, Object?> phoneStub(String phone, int status) => {
      'request': {
        'method': 'POST',
        'urlPath': '/p',
        'bodyPatterns': [
          {
            'matchesJsonPath': {'expression': r'$.phone', 'equalTo': phone},
          },
        ],
      },
      'response': {'status': status},
    };

    void writeMocks(Map<String, String> files) {
      for (final MapEntry(:key, :value) in files.entries) {
        File('${app.path}/mocks/$key')
          ..createSync(recursive: true)
          ..writeAsStringSync(value);
      }
    }

    test('should keep two real numbers apart', () async {
      final engine = await engineOf([
        phoneStub('+9647701234567', 200),
        phoneStub('+9647709999999', 404),
      ]);
      final fake = engine.mockSet.manifest.fake['phone']!;

      final first = engine.handle(postJson('/p', {'phone': fake}))!;
      final second = engine.handle(postJson('/p', {'phone': 'test-value-2'}))!;
      expect({first.status, second.status}, {200, 404});
      engine.dispose();
    });

    test('should write valid fakes when dev_mocks.yaml has none', () async {
      writeMocks({'dev_mocks.yaml': 'version: 1\n'});
      final engine = await engineOf([
        phoneStub('+9647701234567', 200),
        {
          'request': {'method': 'GET', 'urlPath': '/me'},
          'response': {
            'status': 200,
            'jsonBody': {
              'phone': '+9647701234567',
              'email': 'omar.k@shop-mail.iq',
              'card': '4111111111111111',
              'nationalId': '199012345678',
              'text': 'call +9647701234567 now',
            },
          },
        },
      ]);

      expect(engine.issues.where((issue) => issue.isError), isEmpty);
      engine.dispose();
    });

    test('should say when an existing response hides the imported', () async {
      writeMocks({
        'dev_mocks.yaml': 'version: 1\n',
        'endpoints/m.yaml':
            'request: {method: GET, path: /m}\n'
            'responses:\n  - name: mine\n    body: hand written\n',
      });
      File('${app.path}/m.json').writeAsStringSync(
        jsonEncode({
          'request': {
            'method': 'GET',
            'urlPath': '/m',
            'queryParameters': {
              'q': {'equalTo': '1'},
            },
          },
          'response': {'status': 204},
        }),
      );
      final run = await runMock(['import', 'wiremock', 'm.json'], root: app);

      expect(run.code, 0, reason: run.err);
      expect(run.out, contains('"mine" has no `when`'));
    });

    test('should know a long body imported before', () async {
      File('${app.path}/big.json').writeAsStringSync(
        jsonEncode({
          'name': 'big',
          'request': {'method': 'GET', 'urlPath': '/big'},
          'response': {
            'status': 200,
            'jsonBody': [
              for (var id = 0; id < 400; id++) {'id': id, 'name': 'item'},
            ],
          },
        }),
      );
      await runMock(['import', 'wiremock', 'big.json'], root: app);
      final again = await runMock([
        'import',
        'wiremock',
        'big.json',
      ], root: app);

      expect(again.out, contains(' 0 responses written'));
      expect(again.out, isNot(contains('differs from the import')));
      expect(again.out, contains('1 duplicate responses'));
    });
  });

  group('patterns', () {
    test('should match bodies as WireMock does', () async {
      Map<String, Object?> stub(String name, Object pattern) => {
        'name': name,
        'request': {
          'method': 'POST',
          'urlPath': '/$name',
          'bodyPatterns': pattern is List ? pattern : [pattern],
        },
        'response': {'status': 200},
      };
      final engine = await engineOf([
        stub('filter', {
          'matchesJsonPath': r"$[?(@.user.kind == 'vip' && @.total > 5)]",
        }),
        stub('path', {
          'matchesJsonPath': {
            'expression': r'$.items[0].sku',
            'doesNotMatch': 'X.*',
          },
        }),
        stub('both', [
          {'contains': 'one'},
          {'contains': 'two'},
        ]),
        stub('empty', {'absent': true}),
        stub('any', {
          'equalToJson': {
            'id': r'${json-unit.any-string}',
            'code': r'${json-unit.regex}[0-9]{3}',
          },
        }),
      ]);
      bool answers(String name, Object? body) =>
          engine.handle(postJson('/$name', body)) != null;

      expect(
        answers('filter', {
          'user': {'kind': 'vip'},
          'total': 6,
        }),
        isTrue,
      );
      expect(
        answers('filter', {
          'user': {'kind': 'vip'},
          'total': 5,
        }),
        isFalse,
      );
      expect(
        answers('path', {
          'items': [
            {'sku': 'A1'},
          ],
        }),
        isTrue,
      );
      expect(
        answers('path', {
          'items': [
            {'sku': 'X1'},
          ],
        }),
        isFalse,
      );
      // A negative pattern needs the value to be there in WireMock.
      expect(answers('path', {'items': <Object?>[]}), isFalse);
      expect(answers('both', {'a': 'two', 'b': 'one'}), isTrue);
      expect(answers('both', {'a': 'two'}), isFalse);
      expect(answers('empty', null), isTrue);
      expect(answers('empty', {'a': 1}), isFalse);
      expect(answers('any', {'id': 'x', 'code': '123'}), isTrue);
      expect(answers('any', {'id': 'x', 'code': '1234'}), isFalse);
      engine.dispose();
    });

    test('should read Java regular expressions, or refuse them', () {
      bool matches(String java, String text) => RegExp(
        '^(?:${DevMockWireMockPatterns.regExp(java)})\$',
      ).hasMatch(text);

      expect(matches('(?i)bearer .+', 'BEARER x'), isTrue);
      expect(matches('(?s)a.b[.]', 'a\nb.'), isTrue);
      expect(matches('(?s)a.b[.]', 'a\nbc'), isFalse);
      for (final java in [r'\Qa.b\E', r'\p{L}+', 'a++', '(?x)a', '[a-z&&b]']) {
        expect(DevMockWireMockPatterns.regExp(java), isNull, reason: java);
      }
    });

    test('should read plain JSON paths only', () {
      expect(DevMockWireMockPatterns.bodyKey(r'$.a.b[0].c'), 'a.b[0].c');
      expect(DevMockWireMockPatterns.bodyKey(r"$['x.y'].z"), '["x.y"].z');
      for (final path in [r'$', r'$..a', r'$.a[*]', r'$.a.length()', 'a']) {
        expect(DevMockWireMockPatterns.bodyKey(path), isNull, reason: path);
      }
    });
  });
}
