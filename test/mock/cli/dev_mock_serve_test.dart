import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_http_forwarder.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_server.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

void main() {
  final small = '${Directory.current.path}/$cliFixtures/mocks_small';

  late Directory app;
  late Directory mocks;

  setUp(() {
    app = tempFolder('serve');
    mocks = Directory('${app.path}/mocks');
    copyFolder(small, mocks.path);
  });
  tearDown(() => app.deleteSync(recursive: true));

  group('DevMockServer', () {
    late DevMockServer server;
    late Uri base;

    setUp(() async {
      server = DevMockServer(
        DevMockFolder(mocks),
        watch: false,
        pollInterval: const Duration(milliseconds: 100),
      );
      base = await server.start();
    });
    tearDown(() => server.close());

    test('should answer a matched call from the mocks', () async {
      final reply = await httpCall('GET', base.resolve('/v1/items/5'));

      expect(reply.status, 200);
      expect(reply.headers.value('x-item'), '5');
      final body = jsonObject(reply.body);
      expect(body['id'], '5');
      expect(body['count'], isA<int>());
      expect(body['phone'], '964-7700000001');
    });

    test('should answer 404 JSON for a call without a mock', () async {
      final reply = await httpCall('GET', base.resolve('/nope'));

      expect(reply.status, 404);
      expect(jsonObject(reply.body)['error'], 'dev_mock_unmatched');
    });

    test('should send no body after a 204, and leave out a header that is '
        'not ASCII', () async {
      // Arrange
      File('${mocks.path}/endpoints/gone.yaml').writeAsStringSync(
        'request: {method: GET, path: /gone}\n'
        'responses:\n  - {name: ok, status: 204, body: {a: 1}}\n',
      );
      File('${mocks.path}/endpoints/hello.yaml').writeAsStringSync(
        'request: {method: GET, path: /hello}\n'
        'responses:\n  - {name: ok, headers: {X-Name: "مرحبا"}, body: {a: 1}}\n',
      );
      final set = server.reload();

      // Act
      final gone = await httpCall('GET', base.resolve('/gone'));
      final hello = await httpCall('GET', base.resolve('/hello'));

      // Assert
      expect(gone.status, 204);
      expect(gone.headers.contentLength, lessThanOrEqualTo(0));
      expect(hello.status, 200);
      expect(hello.headers.value('x-name'), isNull);
      expect(set.errors, isEmpty);
      expect(set.issues.map((issue) => issue.keyPath), [
        'responses[0].body',
        'responses[0].headers.X-Name',
      ]);
    });

    test('should answer a negative limit with no requests', () async {
      await httpCall('GET', base.resolve('/v1/items/5'));
      final reply = await httpCall(
        'GET',
        base.resolve('/__dev/requests?limit=-1'),
      );

      expect(reply.status, 200);
      expect(jsonObject(reply.body)['requests'], isEmpty);
    });

    test('should answer a call whose query is not UTF-8', () async {
      final reply = await httpCall('GET', base.resolve('/v1/items/5?q=%E9'));

      expect(reply.status, 200);
    });

    test('should keep state between calls', () async {
      final pin = base.resolve('/v1/pin');
      final first = await httpCall('POST', pin, body: {'pin': '0000'});
      final second = await httpCall('POST', pin, body: {'pin': '0000'});
      final third = await httpCall('POST', pin, body: {'pin': '1234'});

      expect(first.status, 401);
      expect(jsonObject(first.body)['attempt'], 1);
      expect(second.status, 401);
      expect(third.status, 423);
    });

    test('should switch scenarios through the admin API', () async {
      // Act
      final switched = await httpCall(
        'POST',
        base.resolve('/__dev/scenario'),
        body: {'scenario': 'locked'},
      );
      final locked = await httpCall(
        'POST',
        base.resolve('/v1/pin'),
        body: {'pin': '1234'},
      );
      final unknown = await httpCall(
        'POST',
        base.resolve('/__dev/scenario'),
        body: {'scenario': 'nope'},
      );
      final stopped = await httpCall('DELETE', base.resolve('/__dev/scenario'));

      // Assert
      expect(switched.status, 200);
      expect(jsonObject(switched.body)['active'], 'locked');
      expect(locked.status, 423);
      expect(unknown.status, 404);
      expect(stopped.status, 200);
      expect(server.engine.activeScenario, isNull);
    });

    test('should serve the admin routes', () async {
      final info = jsonObject(
        (await httpCall('GET', base.resolve('/__dev/'))).body,
      );
      final files = jsonObject(
        (await httpCall('GET', base.resolve('/__dev/mocks'))).body,
      );
      await httpCall('GET', base.resolve('/health'));
      final requests = jsonObject(
        (await httpCall('GET', base.resolve('/__dev/requests'))).body,
      );
      final forced = await httpCall(
        'POST',
        base.resolve('/__dev/force'),
        body: {'endpoint': 'items.get', 'response': 'missing'},
      );
      final missing = await httpCall('GET', base.resolve('/v1/items/5'));
      final unknownRoute = await httpCall('GET', base.resolve('/__dev/nope'));

      expect(info['dev'], 'mock server');
      expect(info['endpoints'], 3);
      expect(info['scenarios'], ['locked']);
      expect(files['files'], isA<Map<String, Object?>>());
      expect((files['files']! as Map).keys, contains('dev_mocks.yaml'));
      final last = (requests['requests']! as List).last as Map;
      expect(last['path'], '/health');
      expect(last['endpoint'], 'health');
      expect(last.containsKey('headers'), isFalse);
      expect(forced.status, 200);
      expect(missing.status, 404);
      expect(unknownRoute.status, 404);
      expect(jsonObject(unknownRoute.body)['routes'], isNotEmpty);
    });

    test('should answer CORS preflights', () async {
      final reply = await httpCall(
        'OPTIONS',
        base.resolve('/v1/pin'),
        headers: {
          'Origin': 'http://localhost:5000',
          'Access-Control-Request-Method': 'POST',
          'Access-Control-Request-Headers': 'content-type',
        },
      );

      expect(reply.status, 204);
      expect(
        reply.headers.value('access-control-allow-origin'),
        'http://localhost:5000',
      );
      expect(
        reply.headers.value('access-control-allow-headers'),
        'content-type',
      );
    });

    test('should reload when a mock file changes', () async {
      // Arrange
      final reloaded = server.reloads.first.timeout(
        const Duration(seconds: 10),
      );

      // Act
      File('${mocks.path}/endpoints/new.yaml').writeAsStringSync('''
id: brand_new
request: {method: GET, path: /v1/new}
responses:
  - name: ok
    body: {fresh: true}
''');
      final set = await reloaded;
      final reply = await httpCall('GET', base.resolve('/v1/new'));

      // Assert
      expect(set.endpoint('brand_new'), isNotNull);
      expect(reply.status, 200);
      expect(jsonObject(reply.body)['fresh'], isTrue);
    });

    test('should answer 500 with a fixed message, never the error', () async {
      // Arrange: a server that fails with a text it must not send.
      final failing = DevMockServer(
        DevMockFolder(mocks),
        watch: false,
        clock: () => throw StateError('secret-value'),
      );
      final url = await failing.start();
      addTearDown(failing.close);

      // Act
      final reply = await httpCall('GET', url.resolve('/v1/items/5'));

      // Assert
      expect(reply.status, 500);
      final body = jsonObject(reply.body);
      expect(body['error'], 'dev_mock_server_error');
      expect(body['message'], DevMockServer.serverErrorMessage);
      expect(reply.body, isNot(contains('secret-value')));
    });
  });

  group('DevMockServer polling', () {
    test('should retry a failed reload on the next poll', () async {
      // Arrange
      final folder = _FlakyFolder(mocks);
      final server = DevMockServer(
        folder,
        watch: false,
        pollInterval: const Duration(milliseconds: 50),
      );
      await server.start();
      addTearDown(server.close);
      final reloaded = server.reloads.first.timeout(
        const Duration(seconds: 10),
      );
      folder.failuresLeft = 1;

      // Act
      File('${mocks.path}/endpoints/later.yaml').writeAsStringSync('''
id: later
request: {method: GET, path: /v1/later}
responses:
  - name: ok
    body: {later: true}
''');
      final set = await reloaded;

      // Assert
      expect(folder.failuresLeft, 0);
      expect(set.endpoint('later'), isNotNull);
    });
  });

  group('DevMockServer protection', () {
    Future<DevMockServer> serve({
      String? adminToken,
      int maxBodyBytes = devMockDefaultMaxBodyBytes,
      bool allowInsecureProxy = false,
      Duration upstreamTimeout = devMockDefaultUpstreamTimeout,
      StringSink? log,
    }) async {
      final server = DevMockServer(
        DevMockFolder(mocks),
        watch: false,
        adminToken: adminToken,
        maxBodyBytes: maxBodyBytes,
        allowInsecureProxy: allowInsecureProxy,
        upstreamTimeout: upstreamTimeout,
        log: log,
      );
      await server.start();
      addTearDown(server.close);
      return server;
    }

    void proxyTo(String url) {
      final manifest = File('${mocks.path}/dev_mocks.yaml');
      manifest.writeAsStringSync(
        manifest.readAsStringSync().replaceFirst(
          'unmatched: error',
          'unmatched: {proxy: "$url"}',
        ),
      );
    }

    test('should refuse a Host that is not this computer', () async {
      final server = await serve();

      final rebound = await httpCall(
        'GET',
        server.address.resolve('/__dev/mocks'),
        headers: {'Host': 'evil.example:${server.address.port}'},
      );
      final local = await httpCall(
        'GET',
        server.address.resolve('/health'),
        headers: {'Host': 'localhost:${server.address.port}'},
      );
      final emulator = await httpCall(
        'GET',
        server.address.resolve('/health'),
        headers: {'Host': '10.0.2.2:${server.address.port}'},
      );

      expect(rebound.status, 403);
      expect(jsonObject(rebound.body)['error'], 'dev_mock_host_refused');
      expect(local.status, 200);
      expect(emulator.status, 200);
    });

    test('should parse Host headers', () {
      expect(DevMockServer.hostOf('LocalHost:8080'), 'localhost');
      expect(DevMockServer.hostOf('[::1]:8080'), '::1');
      expect(DevMockServer.hostOf('127.0.0.1'), '127.0.0.1');
      expect(DevMockServer.hostOf(''), isNull);
    });

    test('should send no CORS headers on the admin API', () async {
      final server = await serve();
      const origin = {'Origin': 'http://localhost:5000'};

      final preflight = await httpCall(
        'OPTIONS',
        server.address.resolve('/__dev/scenario'),
        headers: {...origin, 'Access-Control-Request-Method': 'POST'},
      );
      final info = await httpCall(
        'GET',
        server.address.resolve('/__dev/'),
        headers: origin,
      );

      expect(preflight.status, 403);
      expect(preflight.headers.value('access-control-allow-origin'), isNull);
      expect(info.status, 200);
      expect(info.headers.value('access-control-allow-origin'), isNull);
    });

    test('should send CORS headers to local pages only', () async {
      final server = await serve();

      final foreign = await httpCall(
        'GET',
        server.address.resolve('/health'),
        headers: {'Origin': 'https://evil.example'},
      );
      final local = await httpCall(
        'GET',
        server.address.resolve('/health'),
        headers: {'Origin': 'http://127.0.0.1:5000'},
      );

      expect(foreign.status, 200);
      expect(foreign.headers.value('access-control-allow-origin'), isNull);
      expect(
        local.headers.value('access-control-allow-origin'),
        'http://127.0.0.1:5000',
      );
    });

    test('should take admin changes as JSON only', () async {
      final server = await serve();
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      final request = await client.postUrl(
        server.address.resolve('/__dev/scenario'),
      );
      request.headers.contentType = ContentType.text;
      request.write('{"scenario": "locked"}');
      final response = await request.close();
      await response.drain<void>();

      expect(response.statusCode, 415);
      expect(server.engine.activeScenario, isNull);
    });

    test('should require the admin token when one is set', () async {
      final server = await serve(adminToken: 'tok-123');
      final url = server.address.resolve('/__dev/');

      final without = await httpCall('GET', url);
      final wrong = await httpCall(
        'GET',
        url,
        headers: {'X-Dev-Admin-Token': 'tok-124'},
      );
      final right = await httpCall(
        'GET',
        url,
        headers: {'X-Dev-Admin-Token': 'tok-123'},
      );
      final mock = await httpCall('GET', server.address.resolve('/health'));

      expect(without.status, 401);
      expect(wrong.status, 401);
      expect(right.status, 200);
      expect(mock.status, 200);
    });

    test('should refuse a body over the cap with 413', () async {
      final server = await serve(maxBodyBytes: 16);

      final reply = await httpCall(
        'POST',
        server.address.resolve('/v1/pin'),
        body: {'pin': '0000', 'padding': 'more than sixteen bytes'},
      );

      expect(reply.status, 413);
      expect(jsonObject(reply.body)['error'], 'dev_mock_body_too_large');
    });

    test('should refuse an http proxy to another computer', () async {
      proxyTo('http://api.example.com');
      final log = StringBuffer();
      final server = await serve(log: log);

      final reply = await httpCall('GET', server.address.resolve('/nope'));

      expect(reply.status, 502);
      expect(jsonObject(reply.body)['error'], 'dev_mock_proxy_insecure');
      expect(log.toString(), contains('Unmatched calls go to'));
      expect(log.toString(), contains('--allow-insecure-proxy'));
    });

    test('should proxy every set-cookie and report Authorization', () async {
      // Arrange: a fake real API on this computer.
      const cookie = 'a=1; Expires=Wed, 21 Oct 2026 07:28:00 GMT';
      final api = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => api.close(force: true));
      api.listen((request) async {
        request.response
          ..headers.add('set-cookie', cookie)
          ..headers.add('set-cookie', 'b=2')
          ..write('real ${request.headers.value('authorization')}');
        await request.response.close();
      });
      proxyTo('http://127.0.0.1:${api.port}');
      final log = StringBuffer();
      final server = await serve(log: log);

      // Act
      final reply = await httpCall(
        'GET',
        server.address.resolve('/nope'),
        headers: {'Authorization': 'Bearer test-token'},
      );

      // Assert
      expect(reply.status, 200);
      expect(reply.body, 'real Bearer test-token');
      expect(reply.headers['set-cookie'], [cookie, 'b=2']);
      expect(log.toString(), contains('passing the authorization header'));
    });

    test(
      'should leave out a header that is not ASCII, not the answer',
      () async {
        // Arrange: an API that sends one byte over ASCII, which
        // `HttpServer` itself refuses to write.
        final api = await ServerSocket.bind('127.0.0.1', 0);
        addTearDown(api.close);
        api.listen((socket) {
          socket.listen((_) async {
            socket.add(
              latin1.encode(
                'HTTP/1.1 200 OK\r\nX-Name: caf\u00e9\r\nX-Ok: 1\r\n'
                'Content-Length: 4\r\nConnection: close\r\n\r\nreal',
              ),
            );
            await socket.flush();
            socket.destroy();
          });
        });
        proxyTo('http://127.0.0.1:${api.port}');
        final log = StringBuffer();
        final server = await serve(log: log);

        // Act
        final reply = await httpCall('GET', server.address.resolve('/nope'));

        // Assert
        expect(reply.status, 200);
        expect(reply.body, 'real');
        expect(reply.headers.value('x-ok'), '1');
        expect(reply.headers.value('x-name'), isNull);
        expect(log.toString(), contains('the header x-name is left out'));
      },
    );

    test('should keep the length of a HEAD answer and the query of the proxy '
        'URL', () async {
      // Arrange
      final queries = <String>[];
      final api = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => api.close(force: true));
      api.listen((request) async {
        queries.add(request.uri.toString());
        // Over the size limit of a body: a HEAD has none to refuse.
        request.response.contentLength = 50 * 1024 * 1024;
        await request.response.close();
      });
      proxyTo('http://127.0.0.1:${api.port}/v1?key=base');
      final server = await serve();

      // Act
      final reply = await httpCall('HEAD', server.address.resolve('/f?a=1'));
      await httpCall('HEAD', server.address.resolve('/f'));

      // Assert
      expect(reply.status, 200);
      expect(reply.headers.contentLength, 50 * 1024 * 1024);
      expect(queries, ['/v1/f?key=base&a=1', '/v1/f?key=base']);
    });

    test('should send one CORS origin for a proxied answer', () async {
      // Arrange
      final api = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => api.close(force: true));
      api.listen((request) async {
        request.response.headers
          ..set('access-control-allow-origin', '*')
          ..set('access-control-max-age', '600');
        await request.response.close();
      });
      proxyTo('http://127.0.0.1:${api.port}');
      final server = await serve();

      // Act
      final reply = await httpCall(
        'GET',
        server.address.resolve('/nope'),
        headers: {'Origin': 'http://localhost:5000'},
      );

      // Assert
      expect(reply.headers['access-control-allow-origin'], [
        'http://localhost:5000',
      ]);
      expect(reply.headers.value('access-control-max-age'), '600');
    });

    test('should answer 504 when the real API is too slow', () async {
      final api = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => api.close(force: true));
      // Never answers; closed with the test.
      api.listen((_) {});
      proxyTo('http://127.0.0.1:${api.port}');
      final server = await serve(
        upstreamTimeout: const Duration(milliseconds: 200),
      );

      final reply = await httpCall('GET', server.address.resolve('/nope'));

      expect(reply.status, 504);
      expect(jsonObject(reply.body)['error'], 'dev_mock_proxy_timeout');
    });

    test('should serve mock files only on /__dev/mocks', () async {
      File('${mocks.path}/notes.txt').writeAsStringSync('private notes');
      File('${mocks.path}/README.md').writeAsStringSync('# readme');
      final server = await serve();

      final files = jsonObject(
        (await httpCall('GET', server.address.resolve('/__dev/mocks'))).body,
      );

      final names = (files['files']! as Map).keys;
      expect(names, contains('endpoints/health.yaml'));
      expect(names, isNot(contains('notes.txt')));
      expect(names, isNot(contains('README.md')));
    });
  });

  group('mock serve', () {
    test('should serve until stopped, from the command line', () async {
      final stop = Completer<void>();
      HttpReply? reply;

      final run = await runMock(
        ['serve', '--port', '0', '--scenario', 'locked', '--poll'],
        root: app,
        onServing: (address) async {
          reply = await httpCall('GET', address.resolve('/health'));
          stop.complete();
        },
        waitForStop: () => stop.future,
      );

      expect(run.code, 0, reason: run.err);
      expect(run.out, contains('Serving 3 endpoints of mocks/'));
      expect(run.out, contains('Scenario: locked'));
      expect(reply?.status, 200);
    });

    test(
      'should warn when listening on every network address',
      () async {
        final run = await runMock(
          ['serve', '--port', '0', '--host', '0.0.0.0', '--poll'],
          root: app,
          waitForStop: () async {},
        );

        expect(run.code, 0, reason: run.err);
        expect(run.err, contains('Warning: listening on 0.0.0.0'));
        expect(run.out, contains('Admin token (made up for this run'));
      },
      // Binds every network address: a firewall prompt on macOS.
      tags: ['network'],
    );

    test('should exit 64 for an option without its value', () async {
      final run = await runMock(['serve', '--dir', '--poll'], root: app);

      expect(run.code, 64);
      expect(run.err, contains('--dir needs a value'));
    });

    test('should exit 64 for an unknown scenario', () async {
      final run = await runMock(
        ['serve', '--port', '0', '--scenario', 'nope'],
        root: app,
        waitForStop: () async {},
      );

      expect(run.code, 64);
      expect(run.err, contains('--scenario'));
    });
  });

  group('mock scenario', () {
    test('should switch the scenario of a running mock serve', () async {
      final server = DevMockServer(DevMockFolder(mocks), watch: false);
      final base = await server.start();
      addTearDown(server.close);

      final run = await runMock([
        'scenario',
        'locked',
        '--url',
        '$base',
      ], root: app);
      final list = await runMock([
        'scenario',
        '--list',
        '--url',
        '$base',
      ], root: app);
      final off = await runMock([
        'scenario',
        'off',
        '--url',
        '$base',
      ], root: app);

      expect(run.code, 0, reason: run.err);
      expect(run.out, contains('Scenario locked is active'));
      expect(list.out, contains('* locked'));
      expect(off.code, 0);
      expect(server.engine.activeScenario, isNull);
    });

    test('should take --set, --off and --admin-token', () async {
      final server = DevMockServer(
        DevMockFolder(mocks),
        watch: false,
        adminToken: 'tok',
      );
      final base = await server.start();
      addTearDown(server.close);

      final refused = await runMock([
        'scenario',
        '--set',
        'locked',
        '--url',
        '$base',
      ], root: app);
      final set = await runMock([
        'scenario',
        '--set',
        'locked',
        '--url',
        '$base',
        '--admin-token',
        'tok',
      ], root: app);
      final active = server.engine.activeScenario?.id;
      final off = await runMock([
        'scenario',
        '--off',
        '--url',
        '$base',
        '--admin-token',
        'tok',
      ], root: app);

      expect(refused.code, 1);
      expect(refused.err, contains('--admin-token'));
      expect(set.code, 0, reason: set.err);
      expect(active, 'locked');
      expect(off.code, 0, reason: off.err);
      expect(server.engine.activeScenario, isNull);
    });

    test('should set the WireMock scenario states of the export', () async {
      // Arrange: the export, and a fake WireMock admin API.
      await runMock(['export', 'wiremock'], root: app);
      final calls = <String>[];
      final wiremock = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => wiremock.close(force: true));
      wiremock.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        calls.add('${request.method} ${request.uri.path} $body'.trim());
        request.response.statusCode = request.uri.path.startsWith('/__admin/')
            ? 200
            : 404;
        await request.response.close();
      });

      // Act
      final run = await runMock([
        'scenario',
        'locked',
        '--url',
        'http://127.0.0.1:${wiremock.port}',
      ], root: app);

      // Assert
      expect(run.code, 0, reason: run.err);
      expect(calls, [
        'GET /__dev/',
        'POST /__admin/scenarios/reset',
        'PUT /__admin/scenarios/dev%20scenario/state {"state":"locked"}',
        'PUT /__admin/scenarios/dev%20state%20attempts/state '
            '{"state":"attempts=2"}',
      ]);
    });

    test('should exit 1 when nothing answers', () async {
      final unused = await ServerSocket.bind('127.0.0.1', 0);
      final port = unused.port;
      await unused.close();

      final run = await runMock([
        'scenario',
        'locked',
        '--url',
        'http://127.0.0.1:$port',
      ], root: app);

      expect(run.code, 1);
      expect(run.err, contains('Nothing answers'));
    });
  });

  group('mock scenario', () {
    test('should call the server at server.host', () async {
      // Arrange
      final server = await HttpServer.bind(InternetAddress.loopbackIPv6, 0);
      addTearDown(() => server.close(force: true));
      final paths = <String>[];
      server.listen((request) async {
        paths.add(request.uri.path);
        request.response
          ..headers.contentType = ContentType.json
          ..write('{}');
        await request.response.close();
      });
      File('${mocks.path}/dev_mocks.yaml').writeAsStringSync(
        'version: 1\nserver: {host: "::1", port: ${server.port}}\n',
      );

      // Act
      final run = await runMock(['scenario', 'x'], root: app);

      // Assert
      expect(run.code, 0, reason: run.err);
      expect(paths, ['/__dev/', '/__dev/scenario']);
    });

    test('should explain a --url that is no mock server', () async {
      // Arrange
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((socket) => socket.listen((_) => socket.destroy()));

      for (final scheme in ['http', 'https']) {
        // Act
        final run = await runMock([
          'scenario',
          'x',
          '--url',
          '$scheme://127.0.0.1:${server.port}',
        ], root: app);

        // Assert
        expect(run.code, 1);
        expect(run.err, contains('--url'));
      }
    });

    test('should refuse an admin token a header cannot hold', () async {
      for (final command in [
        ['scenario', 'x'],
        ['serve', '--port', '0'],
      ]) {
        final run = await runMock([
          ...command,
          '--admin-token',
          'سر',
        ], root: app);

        expect(run.code, 64);
        expect(run.err, contains('--admin-token'));
      }
    });

    test('should explain a damaged export', () async {
      File('${mocks.path}/.generated/wiremock/dev_export.json')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('{bad');

      final run = await runMock(['scenario', 'x', '--wiremock'], root: app);

      expect(run.code, 1);
      expect(run.err, contains('dev_export.json is not valid JSON'));
    });

    test('should print an IPv6 address the server answers at', () async {
      final server = DevMockServer(DevMockFolder(mocks), watch: false);
      addTearDown(server.close);

      final address = await server.start(host: '::1');

      expect(address.host, '::1');
      final reply = await httpCall('GET', address.resolve('/v1/items/5'));
      expect(reply.status, 200);
    });
  });

  group('mock scenario --url', () {
    for (final url in ['localhost:8080', 'http://[bad', 'ftp://a', 'x']) {
      test('should explain that $url is not a server URL', () async {
        final run = await runMock(['scenario', 'x', '--url', url], root: app);

        expect(run.code, 64);
        expect(run.err, contains('--url must be a URL such as http://'));
      });
    }
  });

  group('mock record', () {
    test('should write the calls it proxied as mocks', () async {
      // Arrange: a fake real API.
      final api = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => api.close(force: true));
      api.listen((request) async {
        request.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'id': 77, 'path': request.uri.path}));
        await request.response.close();
      });
      final stop = Completer<void>();
      HttpReply? proxied;

      // Act
      final run = await runMock(
        [
          'record',
          '--target',
          'http://127.0.0.1:${api.port}',
          '--port',
          '0',
          '--dir',
          'recorded',
        ],
        root: app,
        onServing: (address) async {
          proxied = await httpCall('GET', address.resolve('/v1/shops/77'));
          stop.complete();
        },
        waitForStop: () => stop.future,
      );

      // Assert
      expect(run.code, 0, reason: '${run.out}\n${run.err}');
      expect(proxied?.status, 200);
      expect(jsonObject(proxied!.body)['path'], '/v1/shops/77');
      final file = File('${app.path}/recorded/endpoints/v1/shops/id/get.yaml');
      expect(file.existsSync(), isTrue, reason: run.out);
      // The YAML writer quotes the path: `{` starts a flow map in YAML.
      expect(file.readAsStringSync(), contains('"/v1/shops/{id}"'));
    });

    test('should refuse an http target on another computer', () async {
      final run = await runMock(
        ['record', '--target', 'http://api.example.com', '--port', '0'],
        root: app,
        waitForStop: () async {},
      );

      expect(run.code, 64);
      expect(run.err, contains('--allow-insecure-proxy'));
    });

    test(
      'should warn when listening on every network address',
      () async {
        final run = await runMock(
          [
            'record',
            '--target',
            'https://api.example.com',
            '--port',
            '0',
            '--host',
            '0.0.0.0',
          ],
          root: app,
          waitForStop: () async {},
        );

        expect(run.code, 0, reason: run.err);
        expect(run.err, contains('Warning: listening on 0.0.0.0'));
        expect(run.out, contains('Nothing was recorded.'));
      },
      // Binds every network address: a firewall prompt on macOS.
      tags: ['network'],
    );
  });
}

/// A folder whose next [failuresLeft] loads fail, as a half-written file
/// can make them.
class _FlakyFolder extends DevMockFolder {
  _FlakyFolder(super.directory);

  int failuresLeft = 0;

  @override
  DevMockSet load({DevMockPrivacyCheck? privacyCheck}) {
    if (failuresLeft > 0) {
      failuresLeft--;
      throw const FileSystemException('Half-written file');
    }
    return super.load(privacyCheck: privacyCheck);
  }
}
