import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// The default cap on a request or response body: 10 MB.
const int devMockDefaultMaxBodyBytes = 10 * 1024 * 1024;

/// The cap on an admin API body: 1 MB.
const int devMockMaxAdminBodyBytes = 1024 * 1024;

/// The default time to connect to the real API, and to wait for each part
/// of its answer: 30 seconds.
const Duration devMockDefaultUpstreamTimeout = Duration(seconds: 30);

/// A body longer than the cap: answered 413 (request) or 502 (upstream).
final class DevMockBodyTooLarge implements Exception {
  /// A body over [maxBytes].
  const DevMockBodyTooLarge(this.maxBytes);

  /// The cap that was passed.
  final int maxBytes;

  @override
  String toString() =>
      'The body is larger than ${devMockFormatBytes(maxBytes)} (pass '
      '--max-body <MB> to allow more).';
}

/// [bytes] as `10 MB` or `512 KB`.
String devMockFormatBytes(int bytes) =>
    bytes >= 1024 * 1024 && bytes % (1024 * 1024) == 0
    ? '${bytes ~/ (1024 * 1024)} MB'
    : '${(bytes / 1024).ceil()} KB';

/// The real API did not connect or answer in time: answered 504.
final class DevMockUpstreamTimeout implements Exception {
  /// A timeout after [timeout] calling [target].
  const DevMockUpstreamTimeout(this.target, this.timeout);

  /// The URL called.
  final Uri target;

  /// How long it waited.
  final Duration timeout;

  @override
  String toString() =>
      '$target did not answer within ${timeout.inSeconds} seconds.';
}

/// A response from the real API, read whole.
final class DevMockForwardedResponse {
  /// [status] with [headers] and [body]; [headerValues] keeps every value
  /// of repeated headers (`set-cookie`), defaulting to [headers].
  DevMockForwardedResponse(
    this.status,
    this.headers,
    this.body, {
    Map<String, List<String>>? headerValues,
    this.headLength,
  }) : headerValues =
           headerValues ??
           {
             for (final entry in headers.entries) entry.key: [entry.value],
           };

  /// The HTTP status.
  final int status;

  /// Headers worth passing on (no transfer headers), names lower case,
  /// repeated values joined by `, `.
  final Map<String, String> headers;

  /// The same headers with each value apart, as sent.
  final Map<String, List<String>> headerValues;

  /// The body, decompressed.
  final List<int> body;

  /// For a HEAD request, the `content-length` the API announced (-1 when it
  /// gave none); null for every other request.
  final int? headLength;
}

/// Sends requests on to a real API: `unmatched: {proxy: …}` in `mock
/// serve`, and every call in `mock record`.
final class DevMockHttpForwarder {
  /// A forwarder to [base] (`https://api.example.com/v1`).
  ///
  /// Connecting, and each wait for the answer, give up after [timeout]
  /// (504); answers longer than [maxBodyBytes] are refused (502).
  /// [onAuthHeader] is called the first time each credential header
  /// (Authorization, Cookie…) is passed on.
  DevMockHttpForwarder(
    this.base, {
    HttpClient? client,
    this.timeout = devMockDefaultUpstreamTimeout,
    this.maxBodyBytes = devMockDefaultMaxBodyBytes,
    this.onAuthHeader,
    this.onSkippedHeader,
  }) : _client = (client ?? HttpClient())
         ..connectionTimeout = timeout
         ..idleTimeout = timeout;

  /// Where requests go: its path is put before the request's path.
  final Uri base;

  /// How long to wait for the connection and for each part of the answer.
  final Duration timeout;

  /// The largest answer passed on.
  final int maxBodyBytes;

  /// Called once per credential header name passed on to [base].
  final void Function(String header)? onAuthHeader;

  /// Called for each header that could not be passed on, in either
  /// direction: HTTP headers hold ASCII text only.
  final void Function(String header)? onSkippedHeader;

  final HttpClient _client;
  final Set<String> _reportedAuthHeaders = {};

  /// Request headers not passed on.
  static const Set<String> _skippedRequestHeaders = {
    'host', 'connection', 'content-length', 'accept-encoding', //
    'transfer-encoding', 'keep-alive', 'upgrade',
  };

  /// Request headers that carry credentials: reported once when passed on.
  static const Set<String> authHeaders = {
    'authorization', 'proxy-authorization', 'cookie', 'x-api-key', //
    'x-auth-token', 'x-csrf-token', 'x-xsrf-token',
  };

  /// Response headers not passed back: the body is sent whole and
  /// decompressed.
  static const Set<String> skippedResponseHeaders = {
    'connection', 'content-length', 'content-encoding', 'transfer-encoding', //
    'keep-alive',
  };

  /// Whether [url] stays on this computer (localhost, 127.x, ::1).
  static bool isLoopbackUrl(Uri url) {
    final host = url.host.toLowerCase();
    if (host == 'localhost' || host.endsWith('.localhost')) return true;
    final address = InternetAddress.tryParse(host);
    return address != null && address.isLoopback;
  }

  /// Whether [url] sends calls over the network unencrypted: `http://` to
  /// another computer.
  static bool isInsecureUrl(Uri url) =>
      url.scheme == 'http' && !isLoopbackUrl(url);

  /// The real URL for [requestUri]: the query of [base] (an API key, say)
  /// is sent with every call, before the call's own.
  Uri target(Uri requestUri) {
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    final query = [
      base.query,
      requestUri.query,
    ].where((part) => part.isNotEmpty).join('&');
    return base.replace(
      path: '$basePath${requestUri.path}',
      query: query.isEmpty ? null : query,
    );
  }

  /// Sends [method] [requestUri] with [headers] and [body] to the real API.
  ///
  /// Throws a [DevMockUpstreamTimeout] when it does not answer in time and
  /// a [DevMockBodyTooLarge] when the answer is too long.
  Future<DevMockForwardedResponse> send(
    String method,
    Uri requestUri,
    Map<String, String> headers,
    List<int> body,
  ) async {
    final url = target(requestUri);
    try {
      final request = await _client.openUrl(method, url).timeout(timeout);
      request.followRedirects = false;
      headers.forEach((name, value) {
        final lower = name.toLowerCase();
        if (_skippedRequestHeaders.contains(lower)) return;
        if (authHeaders.contains(lower) && _reportedAuthHeaders.add(lower)) {
          onAuthHeader?.call(name);
        }
        try {
          request.headers.set(name, value);
        } on FormatException {
          onSkippedHeader?.call(name);
        }
      });
      if (body.isNotEmpty) {
        request.contentLength = body.length;
        request.add(body);
      }
      final response = await request.close().timeout(timeout);
      final declared = response.contentLength;
      final isHead = method.toUpperCase() == 'HEAD';
      if (!isHead && declared > maxBodyBytes) {
        await response.detachSocket().then((socket) => socket.destroy());
        throw DevMockBodyTooLarge(maxBodyBytes);
      }
      final bytes = await devMockReadLimited(
        response.timeout(timeout),
        maxBodyBytes,
      );
      final responseHeaders = <String, String>{};
      final values = <String, List<String>>{};
      response.headers.forEach((name, list) {
        if (skippedResponseHeaders.contains(name)) return;
        responseHeaders[name] = list.join(', ');
        values[name] = List.of(list);
      });
      return DevMockForwardedResponse(
        response.statusCode,
        responseHeaders,
        bytes,
        headerValues: values,
        headLength: isHead ? declared : null,
      );
    } on TimeoutException {
      throw DevMockUpstreamTimeout(url, timeout);
    }
  }

  /// Writes [forwarded] to [response] and closes it; repeated headers
  /// (`set-cookie`) are sent one value each.
  ///
  /// A CORS header the server already set stays as it is: a browser refuses
  /// an answer with two `access-control-allow-origin`.
  Future<void> write(
    HttpResponse response,
    DevMockForwardedResponse forwarded,
  ) async {
    response.statusCode = forwarded.status;
    forwarded.headerValues.forEach((name, values) {
      final isCors = name.toLowerCase().startsWith('access-control-');
      if (isCors && response.headers[name] != null) return;
      for (final value in values) {
        try {
          response.headers.add(name, value);
        } on FormatException {
          onSkippedHeader?.call(name);
        }
      }
    });
    final headLength = forwarded.headLength;
    response.contentLength = headLength ?? forwarded.body.length;
    if (headLength == null) response.add(forwarded.body);
    await response.close();
  }

  /// Stops the client.
  void close() => _client.close(force: true);
}

/// The whole body of [request], at most [maxBytes] long; throws a
/// [DevMockBodyTooLarge] for a longer one.
Future<Uint8List> devMockReadBody(
  HttpRequest request, {
  int maxBytes = devMockDefaultMaxBodyBytes,
}) {
  if (request.contentLength > maxBytes) {
    throw DevMockBodyTooLarge(maxBytes);
  }
  return devMockReadLimited(request, maxBytes);
}

/// The bytes of [stream], at most [maxBytes]; throws a [DevMockBodyTooLarge]
/// as soon as there are more.
Future<Uint8List> devMockReadLimited(
  Stream<List<int>> stream,
  int maxBytes,
) async {
  final builder = BytesBuilder(copy: false);
  await for (final chunk in stream) {
    if (builder.length + chunk.length > maxBytes) {
      throw DevMockBodyTooLarge(maxBytes);
    }
    builder.add(chunk);
  }
  return builder.takeBytes();
}

/// The headers of [request], names lower case, values joined by `, `.
Map<String, String> devMockRequestHeaders(HttpRequest request) {
  final headers = <String, String>{};
  request.headers.forEach((name, values) => headers[name] = values.join(', '));
  return headers;
}
