import 'dart:convert';

import 'package:devscope/src/redaction/debug_credential_headers.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/shared/debug_uri_text.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Masks the parts of an HTTP call (URL, headers, body) through
/// [SensitiveDataRedactor], and describes a masked body for the network
/// inspector, a cURL command or a resend.
///
/// [redactBody] is the cheap step, run when a call is captured: it masks the
/// body and keeps its shape. [describeBody] pretty-prints that result and is
/// run only when the body is shown. Masking is idempotent, so a body masked
/// once can safely be described again.
class DebugHttpRedactor {
  const DebugHttpRedactor({this.redactor = SensitiveDataRedactor.standard});

  final SensitiveDataRedactor redactor;

  /// [text] as JSON when it is JSON, else as the trimmed text; null when it
  /// is blank. How a typed body (a resend, a mock answer) is sent.
  static Object? decodeJsonOrText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    try {
      return jsonDecode(trimmed);
    } on FormatException {
      return trimmed;
    }
  }

  /// One field per line: a single long line loses text in the terminal.
  static const JsonEncoder _prettyJsonEncoder = JsonEncoder.withIndent('  ');

  static const String emptyBody = '(empty)';

  /// How [redactBody] starts the description of a body it cannot keep as
  /// text: multipart form data and binary data.
  static const String formDataBodyPrefix = '(form-data fields: ';
  static const String binaryBodyPrefix = '(binary, ';

  /// Text bodies longer than this many characters are not decoded nor
  /// masked whole: only a masked prefix of [keptPrefixChars] is kept,
  /// followed by [truncatedBodyMarker]. Masking stays fast on the UI isolate
  /// and the network log stays small. A decoded body (a map or a list) keeps
  /// about as much text in all, and each string in it follows the same rule
  /// ([SensitiveDataRedactor.redactValue]).
  static const int maxBodyChars = SensitiveDataRedactor.maxTextChars;

  /// How much of a body over [maxBodyChars] is kept, before masking.
  static const int keptPrefixChars = SensitiveDataRedactor.keptPrefixChars;

  /// What follows the kept prefix of a body over [maxBodyChars]:
  /// `… (truncated, 1048576 bytes)`.
  static const String truncatedBodyMarker =
      SensitiveDataRedactor.truncatedMarker;

  /// True when [redactedBody] is only a description of the real body (form
  /// data, binary) or a part of it (truncated, or a map or list with a cut
  /// value or items left out), so sending it again would send that text
  /// instead.
  static bool isDescribedOnly(Object? redactedBody) {
    if (redactedBody is Map || redactedBody is List) {
      return _holdsTruncatedText(redactedBody, 0);
    }
    return redactedBody is String &&
        (redactedBody.startsWith(formDataBodyPrefix) ||
            redactedBody.startsWith(binaryBodyPrefix) ||
            (redactedBody.endsWith(' bytes)') &&
                redactedBody.contains(truncatedBodyMarker)));
  }

  /// Whether a string in [value], a masked map or list, was cut: the masked
  /// copy is bounded, so this walk is too.
  static bool _holdsTruncatedText(Object? value, int depth) {
    if (value is String) return value.contains(truncatedBodyMarker);
    if (depth > 64) return false;
    if (value is Map) {
      return value.values.any((item) => _holdsTruncatedText(item, depth + 1));
    }
    if (value is List) {
      return value.any((item) => _holdsTruncatedText(item, depth + 1));
    }
    return false;
  }

  /// [uri] with every secret query parameter masked, every personal one cut
  /// to its last four characters, card numbers, IBANs, phone numbers and
  /// tokens in the path masked like free text, opaque path tokens (see
  /// [redactPathSegment]) cut to their last four characters, and any
  /// `user:password@` credentials replaced whole, and secrets in the
  /// fragment masked.
  String redactUrl(Uri uri) {
    var redactedUri = uri;
    if (uri.userInfo.isNotEmpty) {
      redactedUri = redactedUri.replace(
        userInfo: SensitiveDataRedactor.redacted,
      );
    }
    final pathSegments = [
      for (final segment in uri.path.split('/')) debugDecodeUriText(segment),
    ];
    final redactedSegments = [
      for (final segment in pathSegments) redactPathSegment(segment),
    ];
    if (!listEquals(pathSegments, redactedSegments)) {
      redactedUri = redactedUri.replace(
        path: redactedSegments.map(_encodedSegment).join('/'),
      );
    }
    if (uri.hasQuery) {
      final parameters = <String, List<String>>{};
      for (final MapEntry(:key, value: values) in debugQueryParametersOf(
        uri,
      ).entries) {
        parameters.putIfAbsent(redactor.redactPatterns(key), () => []).addAll([
          for (final value in values) redactField(key, value),
        ]);
      }
      redactedUri = redactedUri.replace(queryParameters: parameters);
    }
    // `#access_token=…` (an OAuth redirect) is masked like a query.
    if (uri.hasFragment && uri.fragment.isNotEmpty) {
      final fragment = redactor.redactText(uri.fragment);
      if (fragment != uri.fragment) {
        redactedUri = redactedUri.replace(fragment: fragment);
      }
    }
    return redactedUri.toString();
  }

  /// [segment] of a path, escaped as `Uri(pathSegments: …)` escapes it.
  static String _encodedSegment(String segment) =>
      Uri(pathSegments: ['', segment]).path.substring(1);

  /// A path segment of 24 or more letters, digits, `_` or `-`: the only
  /// shape an opaque token can have.
  static final RegExp _opaqueTokenPattern = RegExp(r'^[A-Za-z0-9_\-]{24,}$');

  /// A canonical UUID: an id, not a secret, so it stays readable.
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
  );

  /// 32 or more hex digits: a hash, a key or a token.
  static final RegExp _hexTokenPattern = RegExp(r'^[0-9a-fA-F]{32,}$');

  /// The words of a segment: `getUserV2` is `get`, `User`, `V`, `2`.
  static final RegExp _wordPattern = RegExp(
    r'[A-Z]+(?![a-z])|[A-Z]?[a-z]+|\d+',
  );
  static final RegExp _digitPattern = RegExp(r'\d');
  static final RegExp _vowelPattern = RegExp('[aeiouyAEIOUY]');
  static final RegExp _separatorPattern = RegExp('[-_]');

  /// [segment] of a URL path, masked: an opaque token
  /// ([isOpaquePathToken], such as `/reset/<token>`) is cut to its last
  /// four characters; anything else (endpoint names, slugs, UUIDs) is
  /// masked like free text.
  String redactPathSegment(String segment) {
    if (isOpaquePathToken(segment)) {
      return SensitiveDataRedactor.maskKeepingTail(segment);
    }
    return redactor.redactText(segment);
  }

  /// Whether [segment] looks random rather than written: 24 or more of
  /// `[A-Za-z0-9_-]` that are 32 or more hex digits, the start of a JWT
  /// (`eyJ…`), or letters and digits whose words are short on average
  /// (`f3Kq9ZpL…`), have few vowels, or are mostly digits with no `-` or
  /// `_` between them.
  ///
  /// Endpoint names, slugs and camel-case words stay readable
  /// (`getUserTransactionHistoryV2`, `flutter-3-44-release-notes-2026`), as
  /// do canonical UUIDs: they are ids, not secrets.
  static bool isOpaquePathToken(String segment) {
    if (!_opaqueTokenPattern.hasMatch(segment)) return false;
    if (_uuidPattern.hasMatch(segment)) return false;
    if (_hexTokenPattern.hasMatch(segment) || segment.startsWith('eyJ')) {
      return true;
    }
    var characters = 0;
    var digits = 0;
    var vowels = 0;
    var words = 0;
    for (final match in _wordPattern.allMatches(segment)) {
      final word = match.group(0)!;
      words++;
      characters += word.length;
      if (_digitPattern.hasMatch(word)) {
        digits += word.length;
      } else {
        vowels += _vowelPattern.allMatches(word).length;
      }
    }
    // Letters only (a slug) or digits only (masked like free text).
    if (digits == 0 || digits == characters) return false;
    final letters = characters - digits;
    // Written words average three or more characters and about two vowels
    // in five letters; random text has short words and few vowels.
    final hasShortWords = characters < 3 * words;
    final hasFewVowels = vowels * 100 < 15 * letters;
    // A run of digits with a few letters, not split by `-` or `_`.
    final isMostlyDigits =
        digits * 2 >= characters && !_separatorPattern.hasMatch(segment);
    return hasShortWords || hasFewVowels || isMostlyDigits;
  }

  /// The header names and values as text, each value masked like a field
  /// of the same name.
  Map<String, String> redactHeaders(Map<String, dynamic> headers) => {
    for (final header in headers.entries)
      if (header.value != null)
        header.key:
            DebugCredentialHeaders.tokenHeaders.contains(
              header.key.toLowerCase(),
            )
            ? SensitiveDataRedactor.redacted
            : redactField(header.key, _headerText(header.value)),
  };

  /// [value] masked as the value of a field named [key].
  String redactField(String key, String value) {
    if (redactor.isSecretKey(key)) return SensitiveDataRedactor.redacted;
    if (redactor.isPartialKey(key)) {
      return SensitiveDataRedactor.maskPersonalField(key, value);
    }
    return redactor.redactText(value);
  }

  /// [data] with every secret and personal field masked: decoded JSON stays
  /// a map or list, and anything that is not text becomes a short
  /// description.
  Object? redactBody(Object? data) {
    if (data == null) return null;
    if (data is FormData) {
      return '$formDataBodyPrefix${data.fields.length}, '
          'files: ${data.files.length})';
    }
    // Only typed bytes (what Dio gives for `ResponseType.bytes` and uploads)
    // are raw data: a plain list of numbers is a JSON array (`[101, 202]`).
    if (data is Uint8List) {
      if (data.isEmpty) return null;
      // Encrypted envelopes and downloads are not text: decoding them would
      // print garbage across many log lines.
      try {
        return _redactBodyText(utf8.decode(data), isRaw: true);
      } on FormatException {
        return '$binaryBodyPrefix${data.length} bytes)';
      }
    }
    if (data is String) return _redactBodyText(data, isRaw: false);
    // A map, a list, or a request model: Dio sends a model's `toJson()`, so
    // its fields are masked by name (its `toString()` when it has none).
    return redactor.redactValue(data);
  }

  /// [text] masked, decoded when it is JSON. Only the raw bytes of a body
  /// ([isRaw]) may be a JSON number or flag: Dio decodes those itself, so a
  /// text `123` it gives is the JSON string `"123"`.
  Object? _redactBodyText(String text, {required bool isRaw}) {
    if (text.length > maxBodyChars) return redactor.truncateAndMask(text);
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      final isScalar = decoded == null || decoded is num || decoded is bool;
      if (isRaw || !isScalar) return redactor.redactValue(decoded);
    } on FormatException {
      // Not JSON: masked as text.
    }
    return redactor.redactText(trimmed);
  }

  /// [redactedBody] (from [redactBody]) as text: JSON one field per line.
  String describeBody(Object? redactedBody) {
    if (redactedBody == null) return emptyBody;
    if (redactedBody is String) {
      return redactedBody.isEmpty ? emptyBody : redactedBody;
    }
    try {
      return _prettyJsonEncoder.convert(redactedBody);
    } on JsonUnsupportedObjectError {
      final text = redactedBody.toString().trim();
      return text.isEmpty ? emptyBody : text;
    }
  }

  static String _headerText(Object? value) =>
      value is List ? value.join(', ') : value.toString();
}
