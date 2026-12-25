import 'package:devscope/dev_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_test_helpers.dart';

void main() {
  group('DevMockEngine on the example shop API', () {
    late DevMockEngine engine;

    setUp(() => engine = testEngine(loadExampleMocks()));
    tearDown(() => engine.dispose());

    test('should answer with the response whose when holds', () {
      // Act
      final bad = engine.handle(
        postJson('/v1/auth/otp/request', {'phone': '123'}),
      )!;
      final ok = engine.handle(
        postJson('/v1/auth/otp/request', {'phone': '964-7700000001'}),
      )!;

      // Assert
      expect(bad.status, 400);
      expect(bad.responseName, 'bad_phone');
      expect(ok.status, 200);
      expect(ok.endpointId, 'auth.otp_request');
      expect(ok.responseName, 'ok');
      expect(ok.label, 'auth.otp_request/ok');
      final body = ok.json! as Map<String, Object?>;
      expect(body['phone'], '964-7700000001');
      expect(body['expiresAt'], '2026-01-02T03:09:05.000Z');
      expect(body['resendInSeconds'], 60);
      expect(ok.headers['Content-Type'], 'application/json');
      expect(ok.headers['X-Request-Id'], hasLength(36));
      expect(ok.body, contains('"phone":"964-7700000001"'));
    });

    test('should lock the PIN after two wrong tries until reset', () {
      // Arrange
      DevMockResult confirm(String pin) =>
          engine.handle(postJson('/v1/auth/pin/confirm', {'pin': pin}))!;

      // Act
      final first = confirm('0000');
      final second = confirm('0000');
      final third = confirm('1234');
      engine.resetState();
      final afterReset = confirm('1234');

      // Assert
      expect(first.status, 401);
      expect(first.json, {'error': 'wrong_pin', 'attempt': 1});
      expect(second.status, 401);
      expect(second.json, {'error': 'wrong_pin', 'attempt': 2});
      expect(third.status, 423);
      expect(third.responseName, 'locked');
      expect(engine.state['pin_attempts'], 0);
      expect(afterReset.status, 200);
      expect(afterReset.json, {'confirmed': true});
    });

    test('should reset the PIN count after a right PIN', () {
      // Act
      engine.handle(postJson('/v1/auth/pin/confirm', {'pin': '0000'}));
      engine.handle(postJson('/v1/auth/pin/confirm', {'pin': '1234'}));

      // Assert
      expect(engine.state['pin_attempts'], 0);
    });

    test('should block the OTP after three wrong codes', () {
      // Act
      final statuses = [
        for (var i = 0; i < 4; i++)
          engine
              .handle(postJson('/v1/auth/otp/verify', {'otp': '111111'}))!
              .status,
      ];

      // Assert
      expect(statuses, [401, 401, 401, 429]);
      expect(engine.state['otp_attempts'], 3);
    });

    test('should render a body file with path parameters', () {
      // Act
      final product = engine.handle(get('/v1/products/7'))!;
      final missing = engine.handle(get('/v1/products/999'))!;

      // Assert
      expect(product.status, 200);
      final body = product.json! as Map<String, Object?>;
      expect(body['id'], '7');
      expect(body['name'], 'Sample product 7');
      expect(body['seller'], {
        'name': 'Test Shop',
        'phone': '964-7700000001',
        'email': 'buyer@example.com',
      });
      expect(body['createdAt'], '2025-12-03T03:04:05.000Z');
      expect(missing.status, 404);
      expect(missing.json, {'error': 'product_not_found', 'id': '999'});
    });

    test('should match query parameters and allow HEAD', () {
      // Act
      final empty = engine.handle(get('/v1/products?category=none'))!;
      final page = engine.handle(get('/v1/products?page=2'))!;
      final head = engine.handle(
        DevMockRequest(method: 'HEAD', path: '/v1/products'),
      )!;

      // Assert
      expect(empty.responseName, 'empty');
      expect(page.responseName, 'ok');
      expect((page.json! as Map<String, Object?>)['page'], 1);
      expect(head.endpointId, 'products.list');
    });

    test('should answer a sequence in call order, repeating the last', () {
      // Act
      final names = [
        for (var i = 0; i < 4; i++)
          engine.handle(get('/v1/orders/5/status'))!.responseName,
      ];

      // Assert
      expect(names, ['pending', 'pending_again', 'shipped', 'shipped']);
    });

    test('should type {{json}} values and count calls with seq', () {
      // Act
      final first = engine.handle(
        postJson('/v1/orders', {
          'items': [
            {'sku': 'SKU-1', 'qty': 2},
          ],
        }),
      )!;
      final second = engine.handle(
        postJson('/v1/orders', {'items': <Object?>[]}),
      )!;
      final outOfStock = engine.handle(
        postJson('/v1/orders', {
          'items': [
            {'sku': 'SKU-0'},
          ],
        }),
      )!;

      // Assert
      expect(first.status, 201);
      expect(first.headers['Location'], '/v1/orders/1');
      final body = first.json! as Map<String, Object?>;
      expect(body['id'], 1);
      expect(body['items'], [
        {'sku': 'SKU-1', 'qty': 2},
      ]);
      expect(body['createdAt'], '2026-01-02T03:04:05.000Z');
      expect((second.json! as Map<String, Object?>)['id'], 2);
      expect(outOfStock.status, 409);
      expect(outOfStock.json, {'error': 'out_of_stock', 'sku': 'SKU-0'});
    });

    test('should serve a path pattern as text with its own content type', () {
      // Act
      final result = engine.handle(get('/static/readme_1.txt'))!;

      // Assert
      expect(result.body, 'Fake file readme_1');
      expect(result.json, isNull);
      expect(result.headers, {'Content-Type': 'text/plain'});
      expect(result.pathParams, {'file': 'readme_1'});
    });

    test('should use the response delay, else the default range', () {
      // Act
      final slow = engine.handle(get('/v1/reports/sales'))!;
      final normal = engine.handle(get('/v1/products/1'))!;

      // Assert
      expect(slow.delay, const Duration(seconds: 3));
      expect(
        (slow.json! as Map<String, Object?>)['generatedAt'],
        testNow.millisecondsSinceEpoch,
      );
      expect(normal.delay.inMilliseconds, inInclusiveRange(50, 150));
    });

    test('should let unmatched requests through by default', () {
      // Act
      final result = engine.handle(get('/v1/unknown'));
      final wrongMethod = engine.handle(
        DevMockRequest(method: 'DELETE', path: '/v1/products'),
      );

      // Assert
      expect(result, isNull);
      expect(wrongMethod, isNull);
      expect(engine.recentEvents.last.isMatched, isFalse);
    });

    test('should answer unmatched requests with a 404 when asked', () {
      // Arrange
      final strict = testEngine(
        loadExampleMocks(),
        unmatched: const DevMockUnmatched.error(),
      );

      // Act
      final result = strict.handle(get('/v1/unknown'))!;

      // Assert
      expect(result.status, 404);
      expect(result.isUnmatched, isTrue);
      expect(result.label, 'unmatched');
      expect(
        (result.json! as Map<String, Object?>)['error'],
        'dev_mock_unmatched',
      );
      strict.dispose();
    });
  });

  group('DevMockEngine scenarios and forced responses', () {
    late DevMockEngine engine;

    setUp(() => engine = testEngine(loadExampleMocks()));
    tearDown(() => engine.dispose());

    test('should start a scenario with its state and forced responses', () {
      // Act
      engine.activateScenario('pin_locked');
      final result = engine.handle(
        postJson('/v1/auth/pin/confirm', {'pin': '1234'}),
      )!;

      // Assert
      expect(engine.activeScenario!.name, 'PIN locked');
      expect(engine.state['pin_attempts'], 2);
      expect(result.status, 423);
      expect(result.isForced, isTrue);
      expect(result.scenarioId, 'pin_locked');
      expect(engine.forcedResponseFor('auth.pin_confirm'), 'locked');
      expect(engine.forcedResponses, isEmpty);
    });

    test('should find a scenario by name and apply its delay and fault', () {
      // Act
      engine.activateScenario('Slow network');
      final products = engine.handle(get('/v1/products/1'))!;
      final order = engine.handle(
        postJson('/v1/orders', {'items': <Object?>[]}),
      )!;

      // Assert
      expect(products.delay, const Duration(seconds: 2));
      expect(order.fault, DevMockFault.timeout);
      expect(order.body, isNull);
      expect(order.responseName, 'timeout');
    });

    test('should stop a scenario and reset its state', () {
      // Arrange
      engine.activateScenario('pin_locked');

      // Act
      engine.activateScenario(null);
      final result = engine.handle(
        postJson('/v1/auth/pin/confirm', {'pin': '1234'}),
      )!;

      // Assert
      expect(engine.activeScenario, isNull);
      expect(result.status, 200);
    });

    test('should reject an unknown scenario', () {
      // Assert
      expect(
        () => engine.activateScenario('nope'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('should force a response by id or route, over the scenario', () {
      // Arrange
      engine.activateScenario('pin_locked');

      // Act
      engine.forceResponse('POST /v1/auth/pin/confirm', 'ok');
      final forced = engine.handle(
        postJson('/v1/auth/pin/confirm', {'pin': '0000'}),
      )!;
      engine.forceResponse('auth.pin_confirm', null);
      final scenario = engine.handle(
        postJson('/v1/auth/pin/confirm', {'pin': '0000'}),
      )!;

      // Assert
      expect(forced.responseName, 'ok');
      expect(forced.isForced, isTrue);
      expect(scenario.responseName, 'locked');
    });

    test('should reject forcing an unknown endpoint or response', () {
      // Assert
      expect(
        () => engine.forceResponse('nope', 'ok'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => engine.forceResponse('products.get', 'nope'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('should clear forced responses', () {
      // Arrange
      engine.forceResponse('products.get', 'not_found');

      // Act
      engine.clearForcedResponses();

      // Assert
      expect(engine.handle(get('/v1/products/1'))!.status, 200);
    });

    test('should set a state value by hand', () {
      // Act
      engine.setState('pin_attempts', 5);

      // Assert
      expect(
        engine.handle(postJson('/v1/auth/pin/confirm', {'pin': '1'}))!.status,
        423,
      );
    });
  });

  group('DevMockEngine events, listeners and reload', () {
    test('should keep a forced response only while the mocks have it', () {
      // Arrange
      DevMockSet setWith(String second) => mockSetOf({
        'a.yaml':
            'request: {method: GET, path: /a}\n'
            'responses: [{name: ok}, {name: $second, status: 500}]\n',
      });
      final engine = testEngine(setWith('down'));
      engine.forceResponse('a', 'down');

      // Act
      engine.load(setWith('down'));
      final kept = engine.handle(get('/a'))!;
      engine.load(setWith('broken'));
      final dropped = engine.handle(get('/a'))!;

      // Assert
      expect(kept.responseName, 'down');
      expect(dropped.responseName, 'ok');
      expect(dropped.isForced, isFalse);
      engine.dispose();
    });

    test('should keep the content type a mock names in any case', () {
      // Arrange
      final engine = testEngine(
        mockSetOf({
          'a.yaml':
              'request: {method: GET, path: /a}\n'
              'responses:\n'
              '  - name: ok\n'
              '    headers: {content-type: application/problem+json}\n'
              '    body: {a: 1}\n',
        }),
      );

      // Act
      final headers = engine.handle(get('/a'))!.headers;

      // Assert
      expect(headers, {'content-type': 'application/problem+json'});
      engine.dispose();
    });

    test('should record events and notify listeners', () async {
      // Arrange
      final engine = testEngine(loadExampleMocks());
      var notified = 0;
      engine.addListener(() => notified++);
      final events = <DevMockEvent>[];
      final subscription = engine.events.listen(events.add);

      // Act
      engine.handle(get('/v1/products/1'));
      engine.handle(get('/v1/nothing'));
      engine.forceResponse('products.get', 'not_found');
      await pumpEventQueue();

      // Assert
      expect(notified, 3);
      expect(events, hasLength(2));
      expect(events.first.isMatched, isTrue);
      expect(events.first.time, testNow);
      expect(events.last.result, isNull);
      expect(engine.recentEvents, hasLength(2));
      await subscription.cancel();
      engine.dispose();
    });

    test('should keep only the most recent events', () {
      // Arrange
      final engine = DevMockEngine(loadExampleMocks(), maxRecentEvents: 3);

      // Act
      for (var i = 0; i < 5; i++) {
        engine.handle(get('/v1/products/$i'));
      }

      // Assert
      expect(engine.recentEvents.map((event) => event.request.path), [
        '/v1/products/2',
        '/v1/products/3',
        '/v1/products/4',
      ]);
      engine.dispose();
    });

    test('should give the same answers for the same seed and clock', () {
      // Arrange
      final first = testEngine(loadExampleMocks(), seed: 9);
      final second = testEngine(loadExampleMocks(), seed: 9);
      final request = postJson('/v1/auth/otp/request', {
        'phone': '964-7700000001',
      });

      // Act
      final a = first.handle(request)!;
      final b = second.handle(request)!;

      // Assert
      expect(a.body, b.body);
      expect(a.headers, b.headers);
      expect(a.delay, b.delay);
    });

    test('should keep state across a reload, and drop it when asked', () {
      // Arrange
      final engine = testEngine(loadExampleMocks());
      engine.handle(postJson('/v1/auth/pin/confirm', {'pin': '0'}));
      engine.activateScenario('slow_network');
      engine.setState('pin_attempts', 1);

      // Act
      engine.load(loadExampleMocks());
      final kept = engine.state['pin_attempts'];
      final scenario = engine.activeScenario?.id;
      engine.load(loadExampleMocks(), keepState: false);

      // Assert
      expect(kept, 1);
      expect(scenario, 'slow_network');
      expect(engine.state['pin_attempts'], 0);
      engine.dispose();
    });
  });

  group('DevMockEngine matching details', () {
    test(
      'should strip the base path and fall through to the next endpoint',
      () {
        // Arrange
        final set = mockSetOf({
          'a_specific.yaml': '''
request: {method: GET, path: /items/special}
responses:
  - name: only_admins
    when: {headers: {X-Role: admin}}
    body: {kind: special}
''',
          'b_generic.yaml': '''
request: {method: ANY, path: "/items/{id}"}
responses:
  - name: generic
    body: {kind: generic, id: "{{request.pathParams.id}}"}
''',
        }, manifest: 'version: 1\nbasePath: /api\n');
        final engine = testEngine(set);

        // Act
        final admin = engine.handle(
          get('/api/items/special', headers: {'x-role': 'admin'}),
        )!;
        final other = engine.handle(get('/api/items/special'))!;
        final posted = engine.handle(postJson('/items/3', {}))!;

        // Assert
        expect(set.issues, isEmpty);
        expect(admin.json, {'kind': 'special'});
        expect(other.json, {'kind': 'generic', 'id': 'special'});
        expect(posted.json, {'kind': 'generic', 'id': '3'});
        engine.dispose();
      },
    );

    test('should match form fields, text bodies and default headers', () {
      // Arrange
      final set = mockSetOf(
        {
          'login.yaml': '''
request: {method: POST, path: /login}
responses:
  - name: form
    when: {body: {user: alice}}
    status: 203
    headers: {content-type: text/plain}
    body: "hi {{request.body.user}}"
  - name: text
    when: {bodyText: {contains: hello}}
    body: plain
    template: false
  - name: empty
    fault: emptyResponse
    status: 503
''',
        },
        manifest: '''
version: 1
defaults:
  status: 202
  headers: {Content-Type: application/json, X-Mock: "yes"}
''',
      );
      final engine = testEngine(set);

      // Act
      final form = engine.handle(
        DevMockRequest(
          method: 'POST',
          path: '/login',
          headers: const {'Content-Type': 'application/x-www-form-urlencoded'},
          body: 'user=alice&x=1',
        ),
      )!;
      final text = engine.handle(
        DevMockRequest(
          method: 'POST',
          path: '/login',
          bodyBytes: [104, 101, 108, 108, 111],
        ),
      )!;
      final empty = engine.handle(
        DevMockRequest(method: 'POST', path: '/login'),
      )!;

      // Assert
      expect(set.issues, isEmpty);
      expect(form.status, 203);
      expect(form.body, 'hi alice');
      expect(form.headers, {'X-Mock': 'yes', 'content-type': 'text/plain'});
      expect(text.status, 202);
      expect(text.body, 'plain');
      expect(empty.status, 503);
      expect(empty.fault, DevMockFault.emptyResponse);
      expect(empty.body, isNull);
      expect(empty.headers['X-Mock'], 'yes');
      engine.dispose();
    });

    test('should serve braces as written when templates are off', () {
      // Arrange
      final set = mockSetOf({
        'raw.yaml': '''
request: {method: GET, path: /raw}
responses:
  - name: ok
    template: false
    body: {text: "{{not a template}}"}
''',
      });
      final engine = testEngine(set);

      // Act
      final result = engine.handle(get('/raw'))!;

      // Assert
      expect(result.json, {'text': '{{not a template}}'});
      engine.dispose();
    });
  });
}
