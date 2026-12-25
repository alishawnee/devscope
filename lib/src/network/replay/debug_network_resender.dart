import 'dart:convert';

import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/redaction/debug_credential_headers.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

/// Sends a captured call again through the app's own client
/// ([DebugKitRequestSender]), so it carries the current sign-in, pinning,
/// logging and chaos like any other call, and shows up in the inspector as
/// a new call.
class DebugNetworkResender {
  const DebugNetworkResender(this._sendRequest);

  final DebugKitRequestSender _sendRequest;

  /// Headers the client sets itself, or that must not be copied.
  static const Set<String> _headersSetByTheClient = {
    ...DebugCredentialHeaders.all,
    'content-length',
    'host',
    'sessionid',
    'x-session-id',
    'x-request-id',
  };

  /// Methods sent without a body. A DELETE keeps its body: many APIs put the
  /// payload there (a batch delete, a reason for unlinking a card).
  static const Set<String> methodsWithoutBody = {'GET', 'HEAD'};

  /// Whether [url] can be sent: a full URL (`https://host/path`). An empty
  /// or relative one would be resolved against the client's base URL and
  /// reach another endpoint.
  static bool isSendableUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    return uri != null && uri.hasScheme && uri.host.isNotEmpty;
  }

  /// True when a resend of [method] to [url] with [bodyText] would send a
  /// masked value (`(redacted)`, `****1234`, plain or percent-encoded)
  /// instead of the real one. The body counts only for a method sent with
  /// one ([sendsBody]): a GET leaves it out. [resend] refuses exactly this.
  static bool wouldSendMaskedValue({
    required String method,
    required String url,
    required String bodyText,
  }) => containsMask(url) || (sendsBody(method) && containsMask(bodyText));

  /// The captured headers a resend leaves out because their value is
  /// masked (`X-Api-Key: (redacted)`), apart from those the client sets
  /// itself: the backend may refuse the call without them.
  static List<String> droppedMaskedHeaders(DebugNetworkCall call) => [
    for (final header in call.requestHeaders.entries)
      if (!_headersSetByTheClient.contains(header.key.toLowerCase()) &&
          containsMask(header.value))
        header.key,
  ];

  /// False when the captured body was form data or binary: only its
  /// description was kept, so it cannot be sent again.
  static bool canResend(DebugNetworkCall call) =>
      !(sendsBody(call.method) &&
          DebugHttpRedactor.isDescribedOnly(call.requestBody));

  /// True when [text] holds a masked value: `(redacted)` or `****1234`,
  /// plain or percent-encoded.
  static bool containsMask(String text) =>
      _containsRawMask(text) || _containsRawMask(_decodedOrSelf(text));

  /// The captured URL for editing, its masks shown as typed (`(redacted)`,
  /// `****1234`) rather than percent-encoded, so they are easy to spot and
  /// replace. Every other escape is kept, so the URL still parses the same.
  static String editableUrlOf(DebugNetworkCall call) => call.url
      .replaceAll(_encodedRedacted, SensitiveDataRedactor.redacted)
      .replaceAll(_encodedMaskPrefix, SensitiveDataRedactor.maskPrefix);

  static final RegExp _encodedRedacted = RegExp(
    '%28redacted%29',
    caseSensitive: false,
  );
  static final RegExp _encodedMaskPrefix = RegExp(
    '(?:%2A){4}',
    caseSensitive: false,
  );

  /// The captured request body as editable text (JSON one field per line).
  static String editableBodyOf(DebugNetworkCall call) {
    final body = call.requestBody;
    if (body == null) return '';
    if (body is String) return body;
    return const JsonEncoder.withIndent('  ').convert(body);
  }

  /// Whether a call of [method] is sent with a body.
  static bool sendsBody(String method) =>
      !methodsWithoutBody.contains(method.toUpperCase());

  /// Sends [call]'s method to [url] (the captured URL when null) with
  /// [bodyText] (JSON, or text when it is not JSON). A GET or HEAD is sent
  /// without a body. Refuses ([DebugResendRefused]) a URL that is not a
  /// full one, a URL or body that still holds a masked value, and a call
  /// whose form data or binary body was not kept ([canResend]). Returns the
  /// response body; throws what the client throws.
  Future<Object?> resend(
    DebugNetworkCall call, {
    String bodyText = '',
    String? url,
  }) {
    final headers = <String, dynamic>{
      for (final header in call.requestHeaders.entries)
        if (!_headersSetByTheClient.contains(header.key.toLowerCase()) &&
            !containsMask(header.value))
          header.key: header.value,
    };
    final method = call.method.toUpperCase();
    final targetUrl = url?.trim() ?? call.url;
    if (!isSendableUrl(targetUrl)) {
      return Future.error(
        DebugResendRefused(
          '"$targetUrl" is not a full URL (https://host/path).',
        ),
      );
    }
    if (wouldSendMaskedValue(
      method: method,
      url: targetUrl,
      bodyText: bodyText,
    )) {
      return Future.error(
        const DebugResendRefused(
          'A masked value is left; replace it before resending.',
        ),
      );
    }
    if (!canResend(call)) {
      return Future.error(
        DebugResendRefused(
          'The ${call.requestBody} body was not kept, so it cannot be resent.',
        ),
      );
    }
    return _sendRequest(
      method: method,
      url: targetUrl,
      headers: headers,
      body: sendsBody(method)
          ? DebugHttpRedactor.decodeJsonOrText(bodyText)
          : null,
    );
  }

  static bool _containsRawMask(String text) =>
      text.contains(SensitiveDataRedactor.redacted) ||
      text.contains(SensitiveDataRedactor.maskPrefix);

  static String _decodedOrSelf(String text) {
    try {
      return Uri.decodeFull(text);
    } on ArgumentError {
      return text;
    } on FormatException {
      return text;
    }
  }
}

/// Why [DebugNetworkResender.resend] refused a call without sending it:
/// nothing reached the backend.
class DebugResendRefused implements Exception {
  const DebugResendRefused(this.message);

  final String message;

  @override
  String toString() => message;
}
