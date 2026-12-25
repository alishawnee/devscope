import 'dart:convert';

import 'package:devscope/src/mock/core/dev_mock_request.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';

/// What the engine answers a request with.
///
/// Wait [delay], then either fail with [fault] or answer [status],
/// [headers] and [body]. [endpointId] and [responseName] say which mock
/// answered, for the network inspector's MOCK badge.
final class DevMockResult {
  /// An answer.
  DevMockResult({
    required this.status,
    required Map<String, String> headers,
    required this.delay,
    this.body,
    this.json,
    this.fault,
    this.endpointId,
    this.responseName,
    this.isUnmatched = false,
    this.isForced = false,
    this.scenarioId,
    Map<String, String> pathParams = const {},
  }) : headers = Map.unmodifiable(headers),
       pathParams = Map.unmodifiable(pathParams);

  /// The HTTP status.
  final int status;

  /// Response headers, as written (names keep their case).
  final Map<String, String> headers;

  /// The body as text; null for none ([DevMockFault.emptyResponse] or a
  /// fault).
  final String? body;

  /// The body as decoded JSON, when it is JSON; saves decoding [body].
  final Object? json;

  /// How long to wait before answering (or failing).
  final Duration delay;

  /// A failure instead of an answer.
  final DevMockFault? fault;

  /// The endpoint that answered; null when [isUnmatched].
  final String? endpointId;

  /// The response that answered; null when [isUnmatched].
  final String? responseName;

  /// Whether no endpoint matched and this is the `unmatched: error` 404.
  final bool isUnmatched;

  /// Whether the response was forced (by a scenario or `forceResponse`).
  final bool isForced;

  /// The scenario active when it answered.
  final String? scenarioId;

  /// The path parameters of the request.
  final Map<String, String> pathParams;

  /// A copy with [status], [headers], [body] or [delay] replaced: for a
  /// `DevMockTransform` that encodes the answer (encrypts the body).
  ///
  /// A new [body] drops [json] unless [json] is given with it, so the two
  /// never disagree; the mock interceptor then decodes the new body itself
  /// for a `json` response type, when the content type is JSON and the text
  /// parses (the text otherwise, as Dio gives it).
  DevMockResult copyWith({
    int? status,
    Map<String, String>? headers,
    String? body,
    Object? json,
    Duration? delay,
  }) => DevMockResult(
    status: status ?? this.status,
    headers: headers ?? this.headers,
    delay: delay ?? this.delay,
    body: body ?? this.body,
    json: body == null ? (json ?? this.json) : json,
    fault: fault,
    endpointId: endpointId,
    responseName: responseName,
    isUnmatched: isUnmatched,
    isForced: isForced,
    scenarioId: scenarioId,
    pathParams: pathParams,
  );

  /// [body] as UTF-8 bytes (empty for none).
  List<int> get bodyBytes => utf8.encode(body ?? '');

  /// `endpoint/response`, as the inspector badge shows it.
  String get label => isUnmatched ? 'unmatched' : '$endpointId/$responseName';

  @override
  String toString() => 'DevMockResult($status $label)';
}

/// One request the engine saw, and what it answered.
final class DevMockEvent {
  /// A request handled at [time].
  const DevMockEvent({
    required this.time,
    required this.request,
    required this.result,
  });

  /// When the engine handled it (from the engine's clock).
  final DateTime time;

  /// The request. It holds what the app sent: mask it before showing it.
  final DevMockRequest request;

  /// The answer; null when the request passed through unmatched.
  final DevMockResult? result;

  /// Whether a mock endpoint answered it.
  bool get isMatched => result != null && !result!.isUnmatched;

  @override
  String toString() =>
      'DevMockEvent(${request.method} ${request.path} -> '
      '${result?.label ?? 'passthrough'})';
}
