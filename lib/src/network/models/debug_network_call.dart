import 'dart:convert';

import 'package:devscope/src/shared/debug_uri_text.dart';

/// How a captured call ended, for the inspector's filter.
enum DebugNetworkCallOutcome {
  pending,
  success,
  clientError,
  serverError,
  failed;

  String get label => switch (this) {
    pending => 'Pending',
    success => '2xx',
    clientError => '4xx',
    serverError => '5xx',
    failed => 'Failed',
  };
}

/// One HTTP call seen by the debug network inspector. Everything in it is
/// already masked (`DebugHttpRedactor`), so it can be shown, copied and
/// exported as is.
class DebugNetworkCall {
  const DebugNetworkCall({
    required this.id,
    required this.method,
    required this.url,
    required this.requestHeaders,
    required this.requestBody,
    required this.startedAt,
    this.statusCode,
    this.responseHeaders = const {},
    this.responseBody,
    this.duration,
    this.responseSizeBytes,
    this.errorDescription,
    this.injectedFault,
    this.mock,
    this.screenLocation,
  });

  final int id;
  final String method;

  /// The full URL, query included, masked.
  final String url;
  final Map<String, String> requestHeaders;

  /// Masked body: a decoded JSON map or list, or text.
  final Object? requestBody;
  final DateTime startedAt;

  final int? statusCode;
  final Map<String, String> responseHeaders;
  final Object? responseBody;
  final Duration? duration;
  final int? responseSizeBytes;

  /// Why the call failed without a status (timeout, no connection, …).
  final String? errorDescription;

  /// Set when the debug network chaos injected the outcome.
  final String? injectedFault;

  /// Set when the kit's mocks answered the call: `endpoint › response`.
  final String? mock;

  /// The app screen that was on top when the call started (masked route),
  /// or null when unknown.
  final String? screenLocation;

  static const String requestIdHeader = 'x-request-id';

  bool get isPending => statusCode == null && errorDescription == null;

  Uri? get uri => Uri.tryParse(url);

  String get host => uri?.host ?? '';

  String get path => uri?.path ?? url;

  /// The request's `x-request-id`, which ties it to the backend's logs.
  String? get requestId {
    for (final header in requestHeaders.entries) {
      if (header.key.toLowerCase() == requestIdHeader) return header.value;
    }
    return null;
  }

  DebugNetworkCallOutcome get outcome {
    final status = statusCode;
    if (status == null) {
      return errorDescription == null
          ? DebugNetworkCallOutcome.pending
          : DebugNetworkCallOutcome.failed;
    }
    if (status >= 500) return DebugNetworkCallOutcome.serverError;
    if (status >= 400) return DebugNetworkCallOutcome.clientError;
    // A 1xx or 3xx answer (a redirect, `304 Not Modified`) is not a failure.
    return DebugNetworkCallOutcome.success;
  }

  /// True when [query] appears in the URL, method, status, request id or
  /// screen, ignoring case.
  bool matchesSearch(String query) {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) return true;
    return (_searchTexts[this] ??= _buildSearchText()).contains(
      normalizedQuery,
    );
  }

  /// Everything search looks in, lower-cased, built on a call's first
  /// search only: the inspector searches up to 500 calls on every key
  /// press, and encoding their bodies each time would stall typing. A call
  /// never changes (completing it makes a new one), so the text stays right;
  /// it is dropped with the call.
  static final Expando<String> _searchTexts = Expando('debugCallSearchText');

  String _buildSearchText() => [
    url,
    if (url.contains('%')) debugReadableUrl(url),
    method,
    '${statusCode ?? ''}',
    requestId ?? '',
    screenLocation ?? '',
    _searchableBody(requestBody),
    _searchableBody(responseBody),
  ].join('\n').toLowerCase();

  /// A body as text for the search (bodies are kept masked).
  static String _searchableBody(Object? body) {
    if (body == null) return '';
    if (body is String) return body;
    try {
      return jsonEncode(body);
    } on JsonUnsupportedObjectError {
      return '$body';
    }
  }

  /// The call with its answer. [requestHeaders], when given, replace the
  /// ones captured at the start: the headers as finally sent, after the
  /// app's own interceptors added theirs (`x-request-id`).
  DebugNetworkCall completedWith({
    Map<String, String>? requestHeaders,
    int? statusCode,
    Map<String, String> responseHeaders = const {},
    Object? responseBody,
    required Duration duration,
    int? responseSizeBytes,
    String? errorDescription,
    String? injectedFault,
    String? mock,
  }) {
    return DebugNetworkCall(
      id: id,
      method: method,
      url: url,
      requestHeaders: requestHeaders ?? this.requestHeaders,
      requestBody: requestBody,
      startedAt: startedAt,
      statusCode: statusCode,
      responseHeaders: responseHeaders,
      responseBody: responseBody,
      duration: duration,
      responseSizeBytes: responseSizeBytes,
      errorDescription: errorDescription,
      injectedFault: injectedFault ?? this.injectedFault,
      mock: mock ?? this.mock,
      screenLocation: screenLocation,
    );
  }
}
