import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_http_forwarder.dart';
import 'package:devscope/src/mock/core/dev_mock_engine.dart';
import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_request.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_result.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';

/// The pure-Dart mock server of `mock serve`: answers with the same
/// engine as the app, reloads when the mocks folder changes, and has an
/// admin API under `/__dev/`.
///
/// Admin API (JSON):
///
/// | Method + path            | Does                                      |
/// |--------------------------|-------------------------------------------|
/// | GET /__dev/               | name, counts, active scenario, issues     |
/// | GET /__dev/mocks          | `{version, files}`: the mocks folder's    |
/// |                          | files, for `DevMockSource.url`             |
/// | GET /__dev/scenarios      | scenarios and the active one              |
/// | POST /__dev/scenario      | `{"scenario": "<id>"}` starts one; null   |
/// |                          | (or DELETE) stops it                      |
/// | POST /__dev/reset         | resets state                              |
/// | GET/POST /__dev/state     | reads / sets state values                 |
/// | POST /__dev/force         | `{"endpoint", "response"}` forces one     |
/// | DELETE /__dev/force       | clears forced responses                   |
/// | GET /__dev/requests       | recent calls (method, path, status,       |
/// |                          | mock), no headers or bodies               |
/// | GET /__dev/issues         | validation issues                         |
/// | POST /__dev/reload        | reads the folder again                    |
///
/// Protection: only callers that name this computer in their `Host`
/// header (localhost, 127.0.0.1, ::1, the emulator aliases 10.0.2.2 and
/// 10.0.3.2, the bound address, this computer's network addresses and
/// [DevMockServer.allowedHosts]) are answered, which stops DNS rebinding.
/// The admin API never sends CORS headers (its preflights get 403), its
/// POST and PUT calls must be `application/json`, and with
/// [DevMockServer.adminToken] every admin call needs the
/// `X-Dev-Admin-Token` header. Mock routes send CORS headers only to pages
/// served from an allowed host (a Flutter web app on localhost).
final class DevMockServer {
  /// A server of the mocks in [folder].
  ///
  /// [watch] reloads on changes with `Directory.watch` (polling every
  /// [pollInterval] where watching is not available, or when false).
  /// A `timeout` fault holds the call [timeoutHold] before dropping it.
  /// Bodies over [maxBodyBytes] are refused (413); the real API of
  /// `unmatched: {proxy}` gets [upstreamTimeout] to connect and answer,
  /// and an `http://` proxy to another computer is refused unless
  /// [allowInsecureProxy].
  DevMockServer(
    this.folder, {
    this.log,
    this.watch = true,
    this.pollInterval = const Duration(seconds: 1),
    this.timeoutHold = const Duration(seconds: 60),
    this.adminToken,
    this.allowedHosts = const {},
    this.maxBodyBytes = devMockDefaultMaxBodyBytes,
    this.upstreamTimeout = devMockDefaultUpstreamTimeout,
    this.allowInsecureProxy = false,
    DateTime Function()? clock,
    Random? random,
  }) : engine = DevMockEngine(
         folder.load(privacyCheck: devMockCliPrivacyCheck()),
         clock: clock,
         random: random,
       );

  /// The mocks folder.
  final DevMockFolder folder;

  /// Where reloads and errors are reported.
  final StringSink? log;

  /// Whether to use file system events (else polling).
  final bool watch;

  /// How often the folder is checked when polling.
  final Duration pollInterval;

  /// How long a `timeout` fault keeps the call open.
  final Duration timeoutHold;

  /// When set, every `/__dev/` call must send it as `X-Dev-Admin-Token`.
  final String? adminToken;

  /// Host names answered besides this computer's own (a tunnel's name).
  final Set<String> allowedHosts;

  /// The largest request body read (the admin API reads at most 1 MB).
  final int maxBodyBytes;

  /// How long the proxy waits for the real API.
  final Duration upstreamTimeout;

  /// Whether an `http://` proxy to another computer is allowed.
  final bool allowInsecureProxy;

  /// The engine answering calls.
  final DevMockEngine engine;

  /// The admin token header.
  static const String adminTokenHeader = 'x-dev-admin-token';

  /// The message of a 500 `dev_mock_server_error`: fixed, as the error
  /// itself (printed to [log]) may name files or hold their content.
  static const String serverErrorMessage =
      'The mock server failed to answer this call. Its console has the '
      'details.';

  /// What [_fingerprint] holds after a failed reload: never a real
  /// fingerprint, so the next poll reloads again.
  static const String _failedFingerprint = '\u0000reload failed';

  /// Host names that always mean this computer: loopback, and the
  /// Android emulator (10.0.2.2) and Genymotion (10.0.3.2) aliases.
  static const Set<String> localHosts = {
    'localhost', '127.0.0.1', '::1', '10.0.2.2', '10.0.3.2', //
  };

  HttpServer? _server;
  StreamSubscription<FileSystemEvent>? _watcher;
  Timer? _poller;
  Timer? _debounce;
  String _fingerprint = '';
  DevMockHttpForwarder? _forwarder;
  String? _announcedProxy;
  final Set<String> _hosts = {};
  final List<String> _lanAddresses = [];
  final StreamController<DevMockSet> _reloads = StreamController.broadcast();

  /// Every reload's new set.
  Stream<DevMockSet> get reloads => _reloads.stream;

  /// Whether CORS headers are added (dev_mocks.yaml `server.cors`).
  bool get cors => engine.mockSet.manifest.server.cors;

  /// This computer's network addresses, when listening on all of them
  /// (`0.0.0.0`); empty otherwise.
  List<String> get lanAddresses => List.unmodifiable(_lanAddresses);

  /// The host names answered, once started.
  Set<String> get answeredHosts => Set.unmodifiable(_hosts);

  /// The address the server listens on, once started.
  Uri get address {
    final server = _server;
    if (server == null) throw StateError('The server is not started.');
    final host = server.address.address;
    return Uri(scheme: 'http', host: host, port: server.port);
  }

  /// Starts listening on [host]:[port] (0 picks a free port) and watching
  /// the folder.
  Future<Uri> start({String host = '127.0.0.1', int port = 0}) async {
    final server = await HttpServer.bind(host, port);
    server.defaultResponseHeaders.clear();
    _server = server;
    _hosts
      ..addAll(localHosts)
      ..add(_bare(host))
      ..add(_bare(server.address.address))
      ..addAll(allowedHosts.map(_bare));
    if (!server.address.isLoopback) {
      _lanAddresses.addAll(await _networkAddresses());
      _hosts.addAll(_lanAddresses.map(_bare));
      try {
        final name = Platform.localHostname.toLowerCase();
        _hosts.addAll([name, if (!name.contains('.')) '$name.local']);
      } on Object {
        // No host name: callers use the addresses.
      }
    }
    server.listen((request) => unawaited(_handle(request)));
    _fingerprint = _safeFingerprint();
    _startWatching();
    announceProxy();
    return address;
  }

  /// Stops the server, the watcher and the engine.
  Future<void> close() async {
    await _watcher?.cancel();
    _poller?.cancel();
    _debounce?.cancel();
    _forwarder?.close();
    await _server?.close(force: true);
    await _reloads.close();
    engine.dispose();
  }

  /// Reads the folder again and serves it, keeping state and the active
  /// scenario.
  DevMockSet reload() {
    final set = folder.load(privacyCheck: devMockCliPrivacyCheck());
    engine.load(set);
    final errors = set.issues.where((issue) => issue.isError).toList();
    log?.writeln(
      'Reloaded: ${set.endpoints.length} endpoints, '
      '${set.scenarios.length} scenarios, ${errors.length} errors.',
    );
    for (final issue in errors.take(10)) {
      log?.writeln('  $issue');
    }
    announceProxy();
    if (!_reloads.isClosed) _reloads.add(set);
    return set;
  }

  /// Prints where unmatched calls go (`unmatched: {proxy}`) when that
  /// changed since the last time: they carry the app's headers,
  /// Authorization and cookies included.
  void announceProxy() {
    final unmatched = engine.mockSet.manifest.unmatched;
    final proxy = unmatched.kind == DevMockUnmatchedKind.proxy
        ? unmatched.proxyUrl
        : null;
    if (proxy == _announcedProxy) return;
    _announcedProxy = proxy;
    if (proxy == null) return;
    final url = Uri.tryParse(proxy);
    log?.writeln(
      'Unmatched calls go to $proxy with their headers (Authorization and '
      'cookies included).',
    );
    if (url != null &&
        DevMockHttpForwarder.isInsecureUrl(url) &&
        !allowInsecureProxy) {
      log?.writeln(
        'Warning: $proxy is http:// to another computer, so those calls '
        'would cross the network unencrypted. They are refused (502); '
        'pass --allow-insecure-proxy to send them anyway.',
      );
    }
  }

  static Future<List<String>> _networkAddresses() async {
    try {
      final interfaces = await NetworkInterface.list();
      return [
        for (final interface in interfaces)
          for (final address in interface.addresses)
            if (!address.isLoopback) address.address,
      ];
    } on SocketException {
      return const [];
    }
  }

  /// [host] lower case, without brackets or an IPv6 zone.
  static String _bare(String host) {
    var bare = host.trim().toLowerCase();
    if (bare.startsWith('[') && bare.endsWith(']')) {
      bare = bare.substring(1, bare.length - 1);
    }
    final zone = bare.indexOf('%');
    return zone < 0 ? bare : bare.substring(0, zone);
  }

  /// The host name of a `Host` header value (`[::1]:8080` is `::1`).
  static String? hostOf(String? header) {
    if (header == null) return null;
    final value = header.trim();
    if (value.isEmpty) return null;
    if (value.startsWith('[')) {
      final close = value.indexOf(']');
      return close < 0 ? null : _bare(value.substring(1, close));
    }
    final colon = value.indexOf(':');
    if (colon >= 0 && value.indexOf(':', colon + 1) < 0) {
      return _bare(value.substring(0, colon));
    }
    return _bare(value);
  }

  // ---- Watching ----------------------------------------------------------

  void _startWatching() {
    if (watch && FileSystemEntity.isWatchSupported && !Platform.isLinux) {
      try {
        final directory = folder.directory;
        // macOS reports real paths (/private/var/… for /var/…).
        final real = _realPath(directory);
        _watcher = Directory(real)
            .watch(recursive: true)
            .listen(
              (event) {
                try {
                  final relative =
                      _inside(real, event.path) ??
                      _inside(directory.path, event.path);
                  if (relative == null) return;
                  if (relative.split('/').any((p) => p.startsWith('.'))) return;
                  _scheduleReload();
                } catch (error) {
                  _report('watching the folder', error);
                }
              },
              onError: (Object error) {
                _report('watching the folder (now polling)', error);
                _startPolling();
              },
            );
        return;
      } on FileSystemException {
        // Fall back to polling.
      }
    }
    _startPolling();
  }

  static String _realPath(Directory directory) {
    try {
      return directory.resolveSymbolicLinksSync();
    } on FileSystemException {
      return directory.path;
    }
  }

  /// [path] relative to [base] with `/`, or null when it is not inside.
  static String? _inside(String base, String path) {
    final from = base.replaceAll(r'\', '/');
    final prefix = from.endsWith('/') ? from : '$from/';
    final to = path.replaceAll(r'\', '/');
    return to.startsWith(prefix) ? to.substring(prefix.length) : null;
  }

  void _startPolling() {
    unawaited(_watcher?.cancel());
    _watcher = null;
    _poller ??= Timer.periodic(pollInterval, (_) {
      final fingerprint = _safeFingerprint();
      if (fingerprint == _fingerprint) return;
      // Remembered now, so the next poll does not push the reload back.
      _fingerprint = fingerprint;
      _scheduleReload();
    });
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      try {
        _fingerprint = _currentFingerprint();
        reload();
      } catch (error) {
        // A half-written file: polling tries again on its next tick.
        _fingerprint = _failedFingerprint;
        _report('reloading', error);
      }
    });
  }

  void _report(String what, Object error) {
    try {
      log?.writeln('Error $what: $error. Still serving the last mocks.');
    } on Object {
      // Nowhere to report.
    }
  }

  String _safeFingerprint() {
    try {
      return _currentFingerprint();
    } catch (error) {
      _report('reading the folder', error);
      return _fingerprint;
    }
  }

  String _currentFingerprint() {
    final directory = folder.directory;
    if (!directory.existsSync()) return '';
    final parts = <String>[];
    for (final entity in directory.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = folder.relativePathOf(entity);
      if (relative.split('/').any((part) => part.startsWith('.'))) continue;
      try {
        final stat = entity.statSync();
        parts.add(
          '$relative|${stat.size}|${stat.modified.microsecondsSinceEpoch}',
        );
      } on FileSystemException {
        // Deleted while listing.
      }
    }
    parts.sort();
    return parts.join('\n');
  }

  // ---- Calls -------------------------------------------------------------

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final path = request.uri.path;
      final isAdmin = path == '/__dev' || path.startsWith('/__dev/');
      final host = hostOf(request.headers.value(HttpHeaders.hostHeader));
      if (host == null || !_hosts.contains(host)) {
        response.persistentConnection = false;
        await _json(response, 403, {
          'error': 'dev_mock_host_refused',
          'message':
              'This mock server answers only calls addressed to this '
              'computer (Host ${host ?? '(none)'} is not one of its names). '
              'Pass --allow-host <name> to add one.',
        });
        return;
      }
      final preflight =
          request.method == 'OPTIONS' &&
          request.headers.value('access-control-request-method') != null;
      if (isAdmin) {
        if (preflight) {
          await _json(response, 403, {
            'error': 'dev_admin_no_cors',
            'message': 'The admin API cannot be called from web pages.',
          });
          return;
        }
        await _admin(request);
        return;
      }
      if (cors) _addCors(request);
      if (cors && preflight) {
        response.statusCode = HttpStatus.noContent;
        await response.close();
        return;
      }
      final List<int> body;
      try {
        body = await devMockReadBody(request, maxBytes: maxBodyBytes);
      } on DevMockBodyTooLarge catch (error) {
        response.persistentConnection = false;
        await _json(response, 413, {
          'error': 'dev_mock_body_too_large',
          'message': '$error',
        });
        return;
      }
      final headers = devMockRequestHeaders(request);
      final result = engine.handle(
        DevMockRequest.fromUri(
          request.method,
          request.uri,
          headers: headers,
          bodyBytes: body.isEmpty ? null : body,
        ),
      );
      if (result == null) {
        await _unmatched(request, headers, body);
        return;
      }
      await _answer(request, result);
    } catch (error) {
      // The details stay on this computer's console: the error can name
      // files or hold their content, and the caller may be on the LAN.
      log?.writeln('Error answering ${request.method} ${request.uri}: $error');
      try {
        await _json(response, 500, {
          'error': 'dev_mock_server_error',
          'message': serverErrorMessage,
        });
      } catch (_) {
        // The response was already sent.
      }
    }
  }

  /// CORS headers for a page served from an allowed host (a Flutter web
  /// app on localhost); pages of other sites get none, so they cannot
  /// read the mocks or use the proxy.
  void _addCors(HttpRequest request) {
    final origin = request.headers.value('origin');
    if (origin == null) return;
    final headers = request.response.headers..set('vary', 'Origin');
    final originHost = Uri.tryParse(origin)?.host;
    if (originHost == null || !_hosts.contains(_bare(originHost))) return;
    headers
      ..set('access-control-allow-origin', origin)
      ..set(
        'access-control-allow-methods',
        'GET, POST, PUT, PATCH, DELETE, OPTIONS, HEAD',
      )
      ..set(
        'access-control-allow-headers',
        request.headers.value('access-control-request-headers') ?? '*',
      )
      ..set('access-control-expose-headers', '*');
  }

  Future<void> _answer(HttpRequest request, DevMockResult result) async {
    final response = request.response;
    if (result.delay > Duration.zero) await Future<void>.delayed(result.delay);
    switch (result.fault) {
      case DevMockFault.timeout:
        await Future<void>.delayed(timeoutHold);
        await _drop(response);
        return;
      case DevMockFault.connectionReset || DevMockFault.offline:
        await _drop(response);
        return;
      case DevMockFault.emptyResponse || null:
        break;
    }
    response.statusCode = result.status;
    result.headers.forEach((name, value) {
      try {
        response.headers.set(name, value);
      } on FormatException {
        log?.writeln(
          'Warning: the header $name of ${request.method} '
          '${request.uri.path} is left out: HTTP headers hold ASCII text '
          'only.',
        );
      }
    });
    final bytes =
        result.fault == DevMockFault.emptyResponse ||
            devMockStatusHasNoBody(result.status)
        ? const <int>[]
        : result.bodyBytes;
    response.contentLength = bytes.length;
    if (request.method != 'HEAD') response.add(bytes);
    await response.close();
  }

  static Future<void> _drop(HttpResponse response) async {
    final socket = await response.detachSocket(writeHeaders: false);
    socket.destroy();
  }

  Future<void> _unmatched(
    HttpRequest request,
    Map<String, String> headers,
    List<int> body,
  ) async {
    final unmatched = engine.mockSet.manifest.unmatched;
    final proxy = unmatched.proxyUrl;
    if (unmatched.kind == DevMockUnmatchedKind.proxy && proxy != null) {
      final url = Uri.tryParse(proxy);
      if (url == null || !url.hasScheme || url.host.isEmpty) {
        await _json(request.response, 502, {
          'error': 'dev_mock_proxy_failed',
          'message': 'unmatched.proxy "$proxy" is not a URL.',
        });
        return;
      }
      if (DevMockHttpForwarder.isInsecureUrl(url) && !allowInsecureProxy) {
        await _json(request.response, 502, {
          'error': 'dev_mock_proxy_insecure',
          'message':
              'unmatched.proxy $proxy is http:// to another computer: the '
              'call (and its Authorization) would cross the network '
              'unencrypted. Use https://, or start `mock serve` with '
              '--allow-insecure-proxy.',
        });
        return;
      }
      final forwarder = _forwarder?.base.toString() == url.toString()
          ? _forwarder!
          : _newForwarder(url);
      try {
        final forwarded = await forwarder.send(
          request.method,
          request.uri,
          headers,
          body,
        );
        await forwarder.write(request.response, forwarded);
      } on DevMockUpstreamTimeout catch (error) {
        await _json(request.response, 504, {
          'error': 'dev_mock_proxy_timeout',
          'message': '$error',
        });
      } on Exception catch (error) {
        await _json(request.response, 502, {
          'error': 'dev_mock_proxy_failed',
          'message': 'The proxy to $proxy failed: $error',
        });
      }
      return;
    }
    await _json(request.response, 404, {
      'error': 'dev_mock_unmatched',
      'message':
          'No mock matches ${request.method} ${request.uri.path}. Add an '
          'endpoint for it, or set `unmatched: {proxy: <api url>}`.',
    });
  }

  DevMockHttpForwarder _newForwarder(Uri url) {
    _forwarder?.close();
    return _forwarder = DevMockHttpForwarder(
      url,
      timeout: upstreamTimeout,
      maxBodyBytes: maxBodyBytes,
      onAuthHeader: (name) => log?.writeln(
        'Warning: passing the $name header of the app on to $url.',
      ),
      onSkippedHeader: (name) => log?.writeln(
        'Warning: the header $name is left out between the app and $url: '
        'HTTP headers hold ASCII text only.',
      ),
    );
  }

  // ---- Admin -------------------------------------------------------------

  static const List<String> _adminRoutes = [
    'GET /__dev/',
    'GET /__dev/mocks',
    'GET /__dev/scenarios',
    'POST /__dev/scenario {"scenario": "<id>"|null}',
    'DELETE /__dev/scenario',
    'POST /__dev/reset',
    'GET /__dev/state',
    'POST /__dev/state {"<key>": <value>}',
    'POST /__dev/force {"endpoint": "<id>", "response": "<name>"|null}',
    'DELETE /__dev/force',
    'GET /__dev/requests',
    'GET /__dev/issues',
    'POST /__dev/reload',
  ];

  Future<void> _admin(HttpRequest request) async {
    final response = request.response;
    final method = request.method;
    final route = request.uri.path.replaceFirst(RegExp(r'^/__dev/?'), '');
    final token = adminToken;
    if (token != null &&
        !_sameText(request.headers.value(adminTokenHeader), token)) {
      await _json(response, 401, {
        'error': 'dev_admin_token',
        'message':
            'Send the admin token printed by `mock serve` as the '
            'X-Dev-Admin-Token header.',
      });
      return;
    }
    if ((method == 'POST' || method == 'PUT' || method == 'PATCH') &&
        request.headers.contentType?.mimeType != ContentType.json.mimeType) {
      await _json(response, 415, {
        'error': 'dev_admin_json_only',
        'message':
            'Admin calls that change something must send '
            'Content-Type: application/json.',
      });
      return;
    }
    final List<int> body;
    try {
      body = await devMockReadBody(request, maxBytes: devMockMaxAdminBodyBytes);
    } on DevMockBodyTooLarge catch (error) {
      response.persistentConnection = false;
      await _json(response, 413, {
        'error': 'dev_mock_body_too_large',
        'message': '$error',
      });
      return;
    }
    Object? input;
    if (body.isNotEmpty) {
      try {
        input = jsonDecode(utf8.decode(body));
      } on FormatException {
        await _json(response, 400, {
          'error': 'bad_json',
          'message': 'The body must be JSON.',
        });
        return;
      }
    }
    final set = engine.mockSet;
    switch ((method, route)) {
      case ('GET', ''):
        await _json(response, 200, _info());
      case ('GET', 'mocks'):
        await _json(response, 200, {
          'version': 1,
          'name': set.manifest.name,
          'files': folder.readFiles(),
        });
      case ('GET', 'scenarios'):
        await _json(response, 200, _scenarios());
      case ('POST', 'scenario') || ('PUT', 'scenario'):
        final id = input is Map ? input['scenario'] : input;
        await _activate(response, id is String ? id : null);
      case ('DELETE', 'scenario'):
        await _activate(response, null);
      case ('POST', 'reset'):
        engine.resetState();
        await _json(response, 200, {'state': engine.state});
      case ('GET', 'state'):
        await _json(response, 200, {'state': engine.state});
      case ('POST', 'state') || ('PUT', 'state'):
        if (input is! Map) {
          await _json(response, 400, {
            'error': 'bad_state',
            'message': 'Send a JSON object of state values: {"otp": 2}.',
          });
          return;
        }
        input.forEach((key, value) => engine.setState('$key', value));
        await _json(response, 200, {'state': engine.state});
      case ('POST', 'force') || ('PUT', 'force'):
        final endpoint = input is Map ? input['endpoint'] : null;
        final name = input is Map ? input['response'] : null;
        if (endpoint is! String) {
          await _json(response, 400, {
            'error': 'bad_force',
            'message':
                'Send {"endpoint": "<id or METHOD /path>", "response": '
                '"<name>"} (response null clears it).',
          });
          return;
        }
        try {
          engine.forceResponse(endpoint, name is String ? name : null);
        } on ArgumentError catch (error) {
          await _json(response, 404, {
            'error': 'unknown_mock',
            'message': '${error.message}',
          });
          return;
        }
        await _json(response, 200, {'forced': engine.forcedResponses});
      case ('DELETE', 'force'):
        engine.clearForcedResponses();
        await _json(response, 200, {'forced': engine.forcedResponses});
      case ('GET', 'requests'):
        final limit = int.tryParse(request.uri.queryParameters['limit'] ?? '');
        final events = engine.recentEvents;
        final shown = limit == null || limit >= events.length
            ? events
            : events.sublist(events.length - max(limit, 0));
        await _json(response, 200, {
          'requests': [for (final event in shown) _event(event)],
        });
      case ('GET', 'issues'):
        await _json(response, 200, {
          'issues': [for (final issue in set.issues) issue.toJson()],
        });
      case ('POST', 'reload'):
        final reloaded = reload();
        await _json(response, 200, {
          'endpoints': reloaded.endpoints.length,
          'errors': reloaded.issues.where((issue) => issue.isError).length,
        });
      default:
        await _json(response, 404, {
          'error': 'unknown_admin_route',
          'message': 'No admin route $method /__dev/$route.',
          'routes': _adminRoutes,
        });
    }
  }

  Future<void> _activate(HttpResponse response, String? id) async {
    try {
      engine.activateScenario(id);
    } on ArgumentError catch (error) {
      await _json(response, 404, {
        'error': 'unknown_scenario',
        'message': '${error.message}',
        'scenarios': [
          for (final scenario in engine.mockSet.scenarios) scenario.id,
        ],
      });
      return;
    }
    await _json(response, 200, _scenarios());
  }

  Map<String, Object?> _info() {
    final set = engine.mockSet;
    return {
      'dev': 'mock server',
      'name': set.manifest.name,
      'endpoints': set.endpoints.length,
      'scenarios': [for (final scenario in set.scenarios) scenario.id],
      'activeScenario': engine.activeScenario?.id,
      'errors': set.issues.where((issue) => issue.isError).length,
      'warnings': set.issues
          .where((issue) => issue.severity == DevMockIssueSeverity.warning)
          .length,
      'routes': _adminRoutes,
    };
  }

  Map<String, Object?> _scenarios() => {
    'active': engine.activeScenario?.id,
    'scenarios': [
      for (final scenario in engine.mockSet.scenarios)
        {
          'id': scenario.id,
          'name': scenario.name,
          if (scenario.description != null) 'description': scenario.description,
        },
    ],
  };

  static Map<String, Object?> _event(DevMockEvent event) {
    final result = event.result;
    return {
      'time': event.time.toUtc().toIso8601String(),
      'method': event.request.method,
      'path': event.request.path,
      'matched': event.isMatched,
      if (result != null) 'status': result.status,
      if (result?.endpointId != null) 'endpoint': result!.endpointId,
      if (result?.responseName != null) 'response': result!.responseName,
      if (result?.fault != null) 'fault': result!.fault!.name,
    };
  }

  /// Whether [given] is [expected], compared in constant time.
  static bool _sameText(String? given, String expected) {
    if (given == null) return false;
    final a = utf8.encode(given);
    final b = utf8.encode(expected);
    var diff = a.length ^ b.length;
    for (var i = 0; i < b.length; i++) {
      diff |= (i < a.length ? a[i] : 0) ^ b[i];
    }
    return diff == 0;
  }

  static Future<void> _json(
    HttpResponse response,
    int status,
    Object? body,
  ) async {
    final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(body));
    response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..contentLength = bytes.length
      ..add(bytes);
    await response.close();
  }
}
