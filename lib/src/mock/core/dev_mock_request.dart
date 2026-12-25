import 'dart:convert';

import 'package:devscope/src/shared/debug_uri_text.dart';
import 'package:meta/meta.dart' show internal;

/// A request as the mock engine sees it, built by the Dio interceptor, the
/// mock server, or a test.
///
/// Header names are lower-cased. The body is decoded lazily: JSON when the
/// content type says JSON (or the text looks like JSON), form fields for
/// `application/x-www-form-urlencoded` and `multipart/form-data` (its files
/// are left out).
final class DevMockRequest {
  /// A request of [method] to [path] (no query; may be percent-encoded).
  DevMockRequest({
    required String method,
    required String path,
    Map<String, List<String>> query = const {},
    Map<String, String> headers = const {},
    this.body,
    this.bodyBytes,
  }) : method = method.toUpperCase(),
       path = path.isEmpty ? '/' : path,
       query = Map.unmodifiable(query),
       headers = Map.unmodifiable({
         for (final entry in headers.entries)
           entry.key.toLowerCase(): entry.value,
       });

  /// A request of [method] to [uri]: its path and query are used.
  factory DevMockRequest.fromUri(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    Object? body,
    List<int>? bodyBytes,
  }) => DevMockRequest(
    method: method,
    path: uri.path,
    query: debugQueryParametersOf(uri),
    headers: headers,
    body: body,
    bodyBytes: bodyBytes,
  );

  /// The method, upper case.
  final String method;

  /// The path, without query.
  final String path;

  /// Every query parameter's values.
  final Map<String, List<String>> query;

  /// Headers with lower-case names.
  final Map<String, String> headers;

  /// The body as the client holds it: a String, or decoded JSON (a Map or
  /// List). Null when there is none, or when [bodyBytes] is given.
  final Object? body;

  /// The raw body bytes (UTF-8 text), when the client has bytes.
  final List<int>? bodyBytes;

  /// The `content-type` header, lower case, or empty.
  String get contentType => (headers['content-type'] ?? '').toLowerCase();

  /// Query parameters for matching and templates: the value, or the list of
  /// values when a parameter repeats.
  late final Map<String, Object?> queryValues = Map.unmodifiable(
    devMockSingleOrList(query),
  );

  /// The body as text: [body] itself, JSON-encoded, or [bodyBytes] decoded.
  late final String bodyText = _bodyText();

  String _bodyText() {
    final bytes = bodyBytes;
    if (bytes != null) return utf8.decode(bytes, allowMalformed: true);
    final value = body;
    if (value == null) return '';
    if (value is String) return value;
    try {
      return jsonEncode(value);
    } on JsonUnsupportedObjectError {
      return '$value';
    }
  }

  /// The decoded body (`value`) and whether it could be decoded (`found`).
  late final ({bool found, Object? value}) decodedBody = _decode();

  ({bool found, Object? value}) _decode() {
    final value = body;
    if (bodyBytes == null && (value is Map || value is List)) {
      return (found: true, value: value);
    }
    final text = bodyText;
    if (text.isEmpty) return (found: false, value: null);
    final type = contentType;
    if (type.contains('x-www-form-urlencoded')) {
      final fields = debugFormFieldsOf(text.trim())..remove('');
      return (found: true, value: devMockSingleOrList(fields));
    }
    if (type.startsWith('multipart/form-data')) {
      final fields = _multipartFields(text);
      return (found: fields != null, value: fields);
    }
    final trimmed = text.trimLeft();
    if (type.contains('json') ||
        trimmed.startsWith('{') ||
        trimmed.startsWith('[')) {
      try {
        return (found: true, value: jsonDecode(text));
      } on FormatException {
        return (found: false, value: null);
      }
    }
    return (found: false, value: null);
  }

  static final RegExp _boundary = RegExp(
    'boundary=(?:"([^"]+)"|([^;\\s]+))',
    caseSensitive: false,
  );
  static final RegExp _partName = RegExp(
    r'^content-disposition:.*?;\s*name="([^"]*)"',
    caseSensitive: false,
    multiLine: true,
  );
  static final RegExp _partFile = RegExp(
    r'^content-disposition:.*?;\s*filename\*?=',
    caseSensitive: false,
    multiLine: true,
  );

  /// The text fields of a multipart body, by name; null when the content
  /// type has no boundary. Files are left out.
  Map<String, Object?>? _multipartFields(String text) {
    // The boundary's case matters: read from the header as sent.
    final match = _boundary.firstMatch(headers['content-type'] ?? '');
    final boundary = match?.group(1) ?? match?.group(2);
    if (boundary == null) return null;
    final fields = <String, List<String>>{};
    for (final part in '\r\n$text'.split('\r\n--$boundary').skip(1)) {
      final split = part.indexOf('\r\n\r\n');
      if (split < 0) continue;
      final head = part.substring(0, split);
      final name = _partName.firstMatch(head)?.group(1);
      if (name == null || _partFile.hasMatch(head)) continue;
      fields.putIfAbsent(name, () => []).add(part.substring(split + 4));
    }
    return devMockSingleOrList(fields);
  }

  /// This request with [body] as its body (and no [bodyBytes]): for a
  /// `DevMockTransform` that decodes the body (decrypts an envelope) before
  /// it is matched.
  DevMockRequest withBody(Object? body) => DevMockRequest(
    method: method,
    path: path,
    query: query,
    headers: headers,
    body: body,
  );

  @override
  String toString() => 'DevMockRequest($method $path)';
}

/// [fields] as mocks match them: the value of a name given once, the list
/// of a repeated one.
@internal
Map<String, Object?> devMockSingleOrList(Map<String, List<String>> fields) => {
  for (final MapEntry(:key, value: values) in fields.entries)
    key: values.length == 1 ? values.single : values,
};
