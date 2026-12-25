import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/core/dev_mock_paths.dart';
import 'package:flutter_test/flutter_test.dart';

DevMockParseResult<DevMockEndpoint> parseEndpoint(String yaml) =>
    DevMockParser.endpoint(yaml, file: 'endpoints/test/item.yaml');

DevMockIssue onlyError(List<DevMockIssue> issues) =>
    issues.where((issue) => issue.isError).single;

void main() {
  group('DevMockParser.manifest', () {
    test('should read every setting of dev_mocks.yaml', () {
      // Arrange
      const yaml = '''
version: 1
name: Shop
defaults:
  delay: {min: 100ms, max: 800ms}
  status: 201
  headers: {Content-Type: application/json}
server: {port: 9090, host: 0.0.0.0, cors: false}
unmatched: {proxy: "https://api.example.com"}
redaction: warn
fake: {phone: "964-7700000001"}
allow: ["4111111111111111"]
basePath: /api
''';

      // Act
      final result = DevMockParser.manifest(yaml);

      // Assert
      expect(result.issues, isEmpty);
      final manifest = result.value!;
      expect(manifest.name, 'Shop');
      expect(manifest.defaults.status, 201);
      expect(
        manifest.defaults.delay,
        const DevMockDelay.range(
          Duration(milliseconds: 100),
          Duration(milliseconds: 800),
        ),
      );
      expect(manifest.defaults.headers, {'Content-Type': 'application/json'});
      expect(manifest.server.port, 9090);
      expect(manifest.server.host, '0.0.0.0');
      expect(manifest.server.cors, isFalse);
      expect(manifest.unmatched.kind, DevMockUnmatchedKind.proxy);
      expect(manifest.unmatched.proxyUrl, 'https://api.example.com');
      expect(manifest.redaction, DevMockRedactionMode.warn);
      expect(manifest.fake, {'phone': '964-7700000001'});
      expect(manifest.allow, ['4111111111111111']);
      expect(manifest.basePath, '/api');
    });

    test('should require version with a fix', () {
      // Act
      final result = DevMockParser.manifest('name: Shop\n');

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.keyPath, 'version');
      expect(issue.message, contains('version: 1'));
      expect(result.value, isNull);
    });

    test('should reject an unknown major version', () {
      // Act
      final result = DevMockParser.manifest('version: 2\n');

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.message, contains('version 2 is not supported'));
      expect(issue.message, contains('Upgrade devscope'));
      expect(issue.line, 1);
    });

    test('should report bad values with their key path', () {
      // Arrange
      const yaml = '''
version: 1
server: {port: 99999}
unmatched: sometimes
redaction: loose
basePath: api/
''';

      // Act
      final result = DevMockParser.manifest(yaml);

      // Assert
      final paths = result.issues.map((issue) => issue.keyPath).toList();
      expect(paths, containsAll(['server.port', 'unmatched', 'redaction']));
      expect(paths, contains('basePath'));
      expect(result.issues.every((issue) => issue.isError), isTrue);
    });

    test('should warn about an unknown key and suggest the right one', () {
      // Act
      final result = DevMockParser.manifest('version: 1\ndefualts: {}\n');

      // Assert
      final issue = result.issues.single;
      expect(issue.severity, DevMockIssueSeverity.warning);
      expect(issue.message, contains('Did you mean "defaults"?'));
      expect(result.value, isNotNull);
    });
  });

  group('DevMockParser.endpoint', () {
    test('should read a full endpoint', () {
      // Arrange
      const yaml = r'''
id: orders.get
description: One order
request:
  method: [get, HEAD]
  path: /v1/orders/{id}
state: views
initialState: 5
responses:
  - name: missing
    status: 404
    when:
      pathParams: {id: {equals: "0"}}
      query: {lang: ar}
      headers: {Authorization: {present: false}}
      body: {user: {id: 7}, "items[0].sku": {matches: '^A\d+$'}}
      bodyText: {contains: hello}
      state: {views: {lessThan: 3}}
    body: {error: not_found}
  - name: ok
    headers: {X-Id: "{{request.pathParams.id}}"}
    bodyFile: bodies/order.json
    template: false
    delay: 1.5s
    setState: increment
  - name: down
    fault: connectionReset
''';

      // Act
      final result = parseEndpoint(yaml);

      // Assert
      expect(result.issues, isEmpty);
      final endpoint = result.value!;
      expect(endpoint.id, 'orders.get');
      expect(endpoint.file, 'endpoints/test/item.yaml');
      expect(endpoint.request.methods, ['GET', 'HEAD']);
      expect(endpoint.request.paramNames, ['id']);
      expect(endpoint.stateKey, 'views');
      expect(endpoint.initialState, 5);
      final missing = endpoint.responses[0];
      expect(missing.status, 404);
      expect(missing.when.body.map((condition) => condition.key), [
        'user.id',
        'items[0].sku',
      ]);
      expect(missing.when.bodyText.single.op, DevMockMatchOp.contains);
      expect(
        missing.when.state.single.matchers.single.op,
        DevMockMatchOp.lessThan,
      );
      final ok = endpoint.responses[1];
      expect(ok.bodyFile, 'bodies/order.json');
      expect(ok.isTemplated, isFalse);
      expect(ok.delay, const DevMockDelay.fixed(Duration(milliseconds: 1500)));
      expect(ok.setState, {
        'views': const DevMockStateUpdate(DevMockStateOp.increment),
      });
      expect(endpoint.responses[2].fault, DevMockFault.connectionReset);
    });

    test('should derive the id from the file path', () {
      // Act
      final result = DevMockParser.endpoint(
        'request: {method: GET, path: /a}\nresponses: [{name: ok}]\n',
        file: 'endpoints/auth/otp_request.yml',
      );

      // Assert
      expect(result.value!.id, 'auth.otp_request');
      expect(DevMockParser.idForFile('endpoints/a/b/c.json'), 'a.b.c');
    });

    test('should name the line and key path of a bad status', () {
      // Arrange
      const yaml = '''
request:
  method: GET
  path: /a
responses:
  - name: ok
    status: abc
''';

      // Act
      final result = parseEndpoint(yaml);

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.file, 'endpoints/test/item.yaml');
      expect(issue.line, 6);
      expect(issue.keyPath, 'responses[0].status');
      expect(issue.message, contains('e.g. 200'));
      expect(
        issue.toString(),
        startsWith('error: endpoints/test/item.yaml:6: responses[0].status:'),
      );
      expect(result.value, isNull);
    });

    test('should report invalid YAML with its line', () {
      // Act
      final result = parseEndpoint('request:\n  method: [GET\n');

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.message, contains('not valid YAML'));
      expect(issue.line, isNotNull);
    });

    test('should report an empty file', () {
      // Act
      final result = parseEndpoint('');

      // Assert
      expect(onlyError(result.issues).message, contains('empty'));
    });

    test('should require request and responses', () {
      // Act
      final result = parseEndpoint('id: a\n');

      // Assert
      final paths = result.issues.map((issue) => issue.keyPath);
      expect(paths, containsAll(['request', 'responses']));
    });

    test('should suggest the right key for a typo', () {
      // Act
      final result = parseEndpoint(
        'request: {method: GET, path: /a}\nrespones: []\n',
      );

      // Assert
      final warning = result.issues.firstWhere((issue) => !issue.isError);
      expect(warning.keyPath, 'respones');
      expect(warning.message, contains('Did you mean "responses"?'));
    });

    for (final (path, expected) in [
      ('v1/a', 'must start with "/"'),
      ('/v1/a?x=1', 'query or fragment'),
      ('/v1/a{id}', 'whole segment'),
      ('/v1/{id}/{id}', 'appears twice'),
      ('/v1/{1x}', 'not a parameter name'),
    ]) {
      test('should reject the path $path', () {
        // Act
        final result = parseEndpoint(
          'request: {method: GET, path: "$path"}\nresponses: [{name: ok}]\n',
        );

        // Assert
        final issue = onlyError(result.issues);
        expect(issue.keyPath, 'request.path');
        expect(issue.message, contains(expected));
      });
    }

    test('should reject both path and pathPattern, and a bad pattern', () {
      // Act
      final both = parseEndpoint(
        'request: {method: GET, path: /a, pathPattern: /b}\n'
        'responses: [{name: ok}]\n',
      );
      final bad = parseEndpoint(
        "request: {method: GET, pathPattern: '/a('}\n"
        'responses: [{name: ok}]\n',
      );

      // Assert
      expect(onlyError(both.issues).message, contains('Keep one'));
      expect(onlyError(bad.issues).keyPath, 'request.pathPattern');
    });

    test('should warn about a non-standard method', () {
      // Act
      final result = parseEndpoint(
        'request: {method: GETT, path: /a}\nresponses: [{name: ok}]\n',
      );

      // Assert
      expect(result.hasErrors, isFalse);
      expect(result.issues.single.message, contains('GET'));
    });

    test('should suggest the right check for an unknown one', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    when: {query: {page: {equal: 1}}}
''');

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.keyPath, 'responses[0].when.query.page.equal');
      expect(issue.message, contains('Did you mean "equals"?'));
    });

    test('should reject a bad regular expression and wrong check values', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    when:
      query: {a: {matches: '('}, b: {present: yes please}, c: {oneOf: x}}
      headers: {d: {lessThan: ten}, e: [1, 2]}
''');

      // Assert
      final paths = result.issues.map((issue) => issue.keyPath).toList();
      expect(
        paths,
        containsAll([
          'responses[0].when.query.a.matches',
          'responses[0].when.query.b.present',
          'responses[0].when.query.c.oneOf',
          'responses[0].when.headers.d.lessThan',
          'responses[0].when.headers.e',
        ]),
      );
    });

    test('should reject a path parameter the path does not have', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: "/orders/{id}"}
responses:
  - name: ok
    when: {pathParams: {orderId: "1"}}
''');

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.keyPath, 'responses[0].when.pathParams.orderId');
      expect(issue.message, contains('Use one of: id'));
    });

    test('should reject duplicate response names', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
  - name: ok
''');

      // Assert
      expect(onlyError(result.issues).message, contains('already used'));
    });

    test('should reject body with bodyFile, and a bodyFile outside', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    body: {}
    bodyFile: ../secret.json
''');

      // Assert
      final messages = result.issues.map((issue) => issue.message).join('\n');
      expect(messages, contains('both body and bodyFile'));
      expect(messages, contains('without ".."'));
    });

    test('should reject a bodyFile that escapes with \\, :, or ~', () {
      for (final bodyFile in [
        r'..\secret.json',
        r'bodies\..\..\secret.json',
        r'\\server\share\a.json',
        'C:/secret.json',
        'bodies/a:b.json',
        '~/secret.json',
        '/etc/passwd',
      ]) {
        // Act
        final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    bodyFile: '$bodyFile'
''');

        // Assert
        expect(
          onlyError(result.issues).message,
          contains('must be relative to the mocks folder'),
          reason: bodyFile,
        );
      }
    });

    test('should accept a bodyFile under bodies/, with \\ as /', () {
      // Assert
      expect(devMockSafeRelativePath('bodies/order.json'), 'bodies/order.json');
      expect(
        devMockSafeRelativePath(r'bodies\order.json'),
        'bodies/order.json',
      );
      expect(devMockSafeRelativePath(r'bodies\..\x.json'), isNull);
      expect(devMockSafeRelativePath('~x.json'), isNull);
      expect(devMockSafeRelativePath(''), isNull);
    });

    for (final bodyFile in [r'bodies\order.json', './bodies/order.json']) {
      test('should store $bodyFile as the set keys its files', () {
        // Act
        final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    bodyFile: '$bodyFile'
''');

        // Assert
        expect(result.hasErrors, isFalse);
        expect(result.value!.responses.single.bodyFile, 'bodies/order.json');
      });
    }

    test('should serve a bodyFile written with \\ from the set', () {
      // Arrange
      final set = DevMockSet.load({
        'dev_mocks.yaml': 'version: 1',
        'endpoints/a.yaml': r'''
request: {method: GET, path: /a}
responses:
  - name: ok
    bodyFile: 'bodies\order.json'
''',
        'bodies/order.json': '{"id": 7}',
      });
      final engine = DevMockEngine(set);
      addTearDown(engine.dispose);

      // Act
      final result = engine.handle(DevMockRequest(method: 'GET', path: '/a'));

      // Assert
      expect(set.hasErrors, isFalse, reason: '${set.issues}');
      expect(result?.json, {'id': 7});
    });

    test('should reject a bare setState without a state key', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    setState: increment
''');

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.keyPath, 'responses[0].setState');
      expect(issue.message, contains('Add `state: <key>`'));
    });

    test('should read every kind of state change', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    setState: {a: decrement, b: {add: 2}, c: {set: reset}, d: locked}
''');

      // Assert
      expect(result.value!.responses.single.setState, {
        'a': const DevMockStateUpdate(DevMockStateOp.decrement),
        'b': const DevMockStateUpdate(DevMockStateOp.add, 2),
        'c': const DevMockStateUpdate(DevMockStateOp.set, 'reset'),
        'd': const DevMockStateUpdate(DevMockStateOp.set, 'locked'),
      });
    });

    test('should reject when in a sequence', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
response_order: sequence
responses:
  - name: one
    when: {query: {a: "1"}}
''');

      // Assert
      expect(onlyError(result.issues).message, contains('sequence'));
    });

    test('should warn that a fault ignores the body, and fix a typo', () {
      // Act
      final ignored = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: down
    fault: timeout
    body: {a: 1}
''');
      final typo = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: down
    fault: timout
''');

      // Assert
      expect(ignored.hasErrors, isFalse);
      expect(ignored.issues.single.message, contains('body is ignored'));
      expect(onlyError(typo.issues).message, contains('"timeout"'));
    });

    test('should reject a bad template with its key path', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    body: {message: "{{nope}}", list: ["{{uuid"]}
    headers: {X-A: "{{now plus=soon}}"}
''');

      // Assert
      final paths = result.issues.map((issue) => issue.keyPath);
      expect(
        paths,
        containsAll([
          'responses[0].body.message',
          'responses[0].body.list[0]',
          'responses[0].headers.X-A',
        ]),
      );
    });

    test('should not check templates when template is false', () {
      // Act
      final result = parseEndpoint('''
request: {method: GET, path: /a}
responses:
  - name: ok
    template: false
    body: {message: "{{nope}}"}
''');

      // Assert
      expect(result.issues, isEmpty);
    });

    test('should reject an undefined fake key when fake keys are known', () {
      // Act
      final result = DevMockParser.endpoint(
        'request: {method: GET, path: /a}\n'
        'responses: [{name: ok, body: {p: "{{fake.phone}}"}}]\n',
        file: 'endpoints/a.yaml',
        fakeKeys: const {'name'},
      );

      // Assert
      final issue = onlyError(result.issues);
      expect(issue.message, contains('{{fake.phone}} is not defined'));
      expect(issue.message, contains('use one of: name'));
    });
  });

  group('numbers written without quotes', () {
    test('should keep the digits and the sign where text is wanted', () {
      // Act
      final manifest = DevMockParser.manifest(
        'version: 1\nfake: {phone: 07700000001, intl: +9647700000001}\n'
        'allow: [07700000002, 12.50]\n',
      );
      final endpoint = DevMockParser.endpoint(
        'request: {method: GET, path: /a}\n'
        'responses: [{name: ok, headers: {X-Code: 0077}}]\n',
        file: 'endpoints/a.yaml',
      );

      // Assert
      expect(manifest.issues, isEmpty);
      expect(manifest.value!.fake, {
        'phone': '07700000001',
        'intl': '+9647700000001',
      });
      expect(manifest.value!.allow, ['07700000002', '12.50']);
      expect(endpoint.value!.responses.single.headers, {'X-Code': '0077'});
    });

    test('should warn in state', () {
      // Act
      final endpoint = DevMockParser.endpoint(
        'request: {method: GET, path: /a}\n'
        'state: otp\n'
        'initialState: 0123\n'
        'responses: [{name: ok, setState: {otp: 0456}}]\n',
        file: 'endpoints/a.yaml',
      );
      final scenario = DevMockParser.scenario(
        'state: {otp: 0789}\n',
        file: 'scenarios/s.yaml',
      );

      // Assert
      expect(
        [...endpoint.issues, ...scenario.issues].map((i) => i.keyPath),
        unorderedEquals([
          'initialState',
          'responses[0].setState.otp',
          'state.otp',
        ]),
      );
    });

    test('should refuse a number JSON cannot hold', () {
      // Act
      final result = DevMockParser.endpoint(
        'request: {method: GET, path: /a}\n'
        'responses: [{name: ok, body: {a: .inf}}]\n',
        file: 'endpoints/a.yaml',
      );

      // Assert
      expect(onlyError(result.issues).keyPath, 'responses[0].body.a');
    });

    test('should warn in a body and in when', () {
      // Act
      final result = DevMockParser.endpoint(
        'request: {method: GET, path: /a}\n'
        'responses:\n'
        '  - when: {query: {phone: 07700000001}}\n'
        '    body: {phone: "0770", codes: [0012, 0, -5, 0.5, 10]}\n',
        file: 'endpoints/a.yaml',
      );

      // Assert
      expect(result.value, isNotNull);
      expect(
        result.issues.map((issue) => issue.keyPath),
        unorderedEquals([
          'responses[0].when.query.phone',
          'responses[0].body.codes[0]',
        ]),
      );
      expect(result.issues.every((issue) => !issue.isError), isTrue);
      expect('${result.issues}', contains('quote it: "0012"'));
    });
  });

  group('DevMockParser.scenario', () {
    test('should read a scenario, its id from the file name', () {
      // Act
      final result = DevMockParser.scenario(
        'name: Locked\nstate: {attempts: 3}\nforce: {a.b: locked}\n'
        'delay: 2s\nfault: null\n',
        file: 'scenarios/locked.yaml',
      );

      // Assert
      expect(result.issues, isEmpty);
      final scenario = result.value!;
      expect(scenario.id, 'locked');
      expect(scenario.name, 'Locked');
      expect(scenario.state, {'attempts': 3});
      expect(scenario.force, {'a.b': 'locked'});
      expect(scenario.delay, const DevMockDelay.fixed(Duration(seconds: 2)));
      expect(scenario.fault, isNull);
    });

    test('should reject a list as a state value', () {
      // Act
      final result = DevMockParser.scenario(
        'state: {a: [1]}\n',
        file: 'scenarios/x.yaml',
      );

      // Assert
      expect(onlyError(result.issues).keyPath, 'state.a');
      expect(result.value, isNull);
    });
  });
}
