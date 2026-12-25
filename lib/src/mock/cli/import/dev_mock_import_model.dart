import 'dart:convert';

import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';

/// One response read from a collection, spec or recording, before it is
/// cleaned and written as a mock.
final class DevMockImportedResponse {
  /// A response named [name].
  const DevMockImportedResponse({
    required this.name,
    required this.status,
    this.headers = const {},
    this.body,
    this.description,
    this.when,
    this.setState = const {},
    this.delay,
    this.fault,
  });

  /// Its name in the source (an example title); cleaned when written.
  final String name;

  /// The HTTP status.
  final int status;

  /// Response headers as found; secrets are stripped when written.
  final Map<String, String> headers;

  /// A JSON value (Map, List, num, bool), text, or null for none.
  final Object? body;

  /// A note from the source.
  final String? description;

  /// When it answers, for sources that say so (WireMock); values that look
  /// real are replaced when written.
  final DevMockWhen? when;

  /// State changes, for sources that have them.
  final Map<String, DevMockStateUpdate> setState;

  /// How long the source waits before it answers.
  final DevMockDelay? delay;

  /// A failure instead of an answer.
  final DevMockFault? fault;
}

/// One endpoint read from a source.
final class DevMockImportedEndpoint {
  /// [method] [path] with [responses].
  const DevMockImportedEndpoint({
    required this.method,
    required this.path,
    required this.idHint,
    required this.responses,
    this.pathPattern,
    this.description,
    this.source,
  });

  /// The HTTP method, upper case.
  final String method;

  /// The path with `{param}`s, without host or query; not used with
  /// [pathPattern].
  final String path;

  /// A regular expression for the whole path, instead of [path].
  final String? pathPattern;

  /// The wanted id (`auth.login`); made valid and unique when written.
  final String idHint;

  /// What the endpoint answered with, in source order.
  final List<DevMockImportedResponse> responses;

  /// A note from the source.
  final String? description;

  /// Where it was read (a file, a folder in a collection), for comments.
  final String? source;

  /// `METHOD /path`.
  String get key => '$method ${pathPattern ?? path}';
}

/// What an importer read: endpoints, and notes on what it left out.
final class DevMockImportBatch {
  /// The [endpoints] read from a source of [format].
  const DevMockImportBatch({
    required this.format,
    required this.source,
    required this.endpoints,
    this.notes = const [],
    this.environment = const {},
    this.hasConditions = false,
  });

  /// `bruno`, `postman`, `openapi`, `har`, `wiremock` or `record`.
  final String format;

  /// The file or folder read, as given.
  final String source;

  /// The endpoints.
  final List<DevMockImportedEndpoint> endpoints;

  /// What was skipped and why (never real values).
  final List<String> notes;

  /// The environment variables substituted while reading (`--env`), by
  /// name: their values (6 characters or more) are replaced wherever they
  /// appear, as they may be tokens or test accounts.
  final Map<String, String> environment;

  /// Whether the source says when each response answers, so two equal
  /// answers with different conditions are not duplicates.
  final bool hasConditions;
}

/// A source that cannot be imported: printed, exit 1.
final class DevMockImportException implements Exception {
  /// A failure explained by [message].
  const DevMockImportException(this.message);

  /// What is wrong and how to fix it.
  final String message;

  @override
  String toString() => message;
}

/// [body], a JSON text, as a mock body: decoded, but a single JSON string
/// (`"done"`) stays as written, because a text body is sent as it is and
/// would lose its quotes. Null when [body] is not JSON.
({Object? value})? devMockBodyOfJson(String body) {
  final text = body.trim();
  try {
    final value = jsonDecode(text);
    return (value: value is String ? text : value);
  } on FormatException {
    return null;
  }
}

/// [value], an example of a JSON body, as a mock body: a text becomes a
/// JSON string, unless it is a JSON object or list written as text.
Object? devMockJsonExample(Object? value) {
  if (value is! String) return value;
  final decoded = devMockBodyOfJson(value)?.value;
  return decoded is Map || decoded is List ? value : jsonEncode(value);
}
