import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/import/dev_mock_har_importer.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_http_forwarder.dart';

/// The recording proxy of `mock record`: every call is sent on to
/// [target], answered with the real response, and kept as a
/// [DevMockRecordedExchange] to write as mocks.
final class DevMockRecorder {
  /// A recorder in front of [target].
  ///
  /// Bodies longer than [maxBodyBytes] are refused; the real API gets
  /// [timeout] to connect and answer.
  DevMockRecorder(
    this.target, {
    this.log,
    HttpClient? client,
    this.maxBodyBytes = devMockDefaultMaxBodyBytes,
    Duration timeout = devMockDefaultUpstreamTimeout,
  }) : _forwarder = DevMockHttpForwarder(
         target,
         client: client,
         timeout: timeout,
         maxBodyBytes: maxBodyBytes,
         onAuthHeader: (name) =>
             log?.writeln('Note: passing the $name header on to $target.'),
         onSkippedHeader: (name) => log?.writeln(
           'Warning: the header $name is left out: HTTP headers hold ASCII '
           'text only.',
         ),
       );

  /// The real API.
  final Uri target;

  /// Where each call is reported (method, path, status; no bodies).
  final StringSink? log;

  /// The largest request or response body recorded.
  final int maxBodyBytes;

  final DevMockHttpForwarder _forwarder;
  final List<DevMockRecordedExchange> _exchanges = [];
  final Set<Future<void>> _inFlight = {};
  HttpServer? _server;

  /// The calls recorded so far.
  List<DevMockRecordedExchange> get exchanges => List.unmodifiable(_exchanges);

  /// Starts listening on [host]:[port] (0 picks a free port).
  Future<Uri> start({String host = '127.0.0.1', int port = 0}) async {
    final server = await HttpServer.bind(host, port);
    server.defaultResponseHeaders.clear();
    _server = server;
    server.listen((request) {
      final call = _handle(request);
      _inFlight.add(call);
      unawaited(call.whenComplete(() => _inFlight.remove(call)));
    });
    return Uri(scheme: 'http', host: server.address.address, port: server.port);
  }

  /// Stops listening, after the calls still running are recorded (at
  /// most [grace]).
  Future<void> close({Duration grace = const Duration(seconds: 5)}) async {
    if (_inFlight.isNotEmpty) {
      await Future.wait(_inFlight.toList()).timeout(grace, onTimeout: () => []);
    }
    await _server?.close(force: true);
    _forwarder.close();
  }

  Future<void> _handle(HttpRequest request) async {
    final List<int> body;
    try {
      body = await devMockReadBody(request, maxBytes: maxBodyBytes);
    } on DevMockBodyTooLarge catch (error) {
      log?.writeln('  ${request.method} ${request.uri.path} refused: $error');
      await _fail(request, HttpStatus.requestEntityTooLarge, '$error');
      return;
    } catch (error) {
      log?.writeln('  ${request.method} ${request.uri.path} failed: $error');
      await _fail(request, HttpStatus.badRequest, 'the body was not read.');
      return;
    }
    try {
      final forwarded = await _forwarder.send(
        request.method,
        request.uri,
        devMockRequestHeaders(request),
        body,
      );
      String? text;
      try {
        text = utf8.decode(forwarded.body);
      } on FormatException {
        text = null;
      }
      // Kept before the answer is written, so a stop right after the
      // app gets it still writes the call.
      _exchanges.add(
        DevMockRecordedExchange(
          method: request.method.toUpperCase(),
          url: request.uri,
          status: forwarded.status,
          headers: forwarded.headers,
          body: text,
          mimeType: forwarded.headers['content-type'] ?? '',
        ),
      );
      log?.writeln(
        '  ${request.method} ${request.uri.path} → ${forwarded.status}',
      );
      await _forwarder.write(request.response, forwarded);
    } catch (error) {
      log?.writeln('  ${request.method} ${request.uri.path} failed: $error');
      await _fail(
        request,
        error is DevMockUpstreamTimeout
            ? HttpStatus.gatewayTimeout
            : HttpStatus.badGateway,
        error is DevMockUpstreamTimeout || error is DevMockBodyTooLarge
            ? 'the answer of $target was refused: $error'
            : 'the call to $target failed.',
      );
    }
  }

  static Future<void> _fail(
    HttpRequest request,
    int status,
    String message,
  ) async {
    try {
      request.response
        ..statusCode = status
        ..persistentConnection = false
        ..write('dev mock record: $message');
      await request.response.close();
    } catch (_) {
      // Already answered, or the app hung up.
    }
  }
}
