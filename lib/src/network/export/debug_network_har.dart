import 'dart:convert';

import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/shared/debug_uri_text.dart';

/// [calls] as an HTTP Archive (HAR 1.2), oldest first, for browser dev tools
/// or a proxy. Every value in it is the masked one.
String debugHarFor(List<DebugNetworkCall> calls, {String appVersion = ''}) =>
    const JsonEncoder.withIndent(
      '  ',
    ).convert(debugHarMapFor(calls, appVersion: appVersion));

/// [debugHarFor] as JSON values, not yet encoded.
Map<String, Object?> debugHarMapFor(
  List<DebugNetworkCall> calls, {
  String appVersion = '',
}) {
  final orderedCalls = [...calls]
    ..sort((first, second) => first.startedAt.compareTo(second.startedAt));
  return {
    'log': {
      'version': '1.2',
      'creator': {'name': 'devscope', 'version': appVersion},
      'entries': [for (final call in orderedCalls) _entryFor(call)],
    },
  };
}

Map<String, Object?> _entryFor(DebugNetworkCall call) {
  final uri = call.uri;
  // A call still waiting has no duration yet. The HAR format allows -1
  // only for the optional timings, never for `time`, `send`, `wait` or
  // `receive`, so it counts as 0 (importers refuse the file otherwise).
  final durationMilliseconds = call.duration?.inMilliseconds ?? 0;
  return {
    'startedDateTime': call.startedAt.toUtc().toIso8601String(),
    'time': durationMilliseconds,
    'request': {
      'method': call.method,
      'url': call.url,
      'httpVersion': 'HTTP/1.1',
      'headers': _headersOf(call.requestHeaders),
      'queryString': [
        if (uri != null)
          for (final parameter in debugQueryParametersOf(uri).entries)
            for (final value in parameter.value)
              {'name': parameter.key, 'value': value},
      ],
      'cookies': const <Object>[],
      'headersSize': -1,
      'bodySize': -1,
      if (call.requestBody != null)
        'postData': {
          'mimeType': _mimeTypeOf(call.requestHeaders, call.requestBody),
          'text': _bodyText(call.requestBody),
        },
    },
    'response': {
      'status': call.statusCode ?? 0,
      'statusText': call.errorDescription ?? '',
      'httpVersion': 'HTTP/1.1',
      'headers': _headersOf(call.responseHeaders),
      'cookies': const <Object>[],
      'content': {
        'size': call.responseSizeBytes ?? -1,
        'mimeType': _mimeTypeOf(call.responseHeaders, call.responseBody),
        if (call.responseBody != null) 'text': _bodyText(call.responseBody),
      },
      'redirectURL': '',
      'headersSize': -1,
      'bodySize': call.responseSizeBytes ?? -1,
    },
    'cache': const <String, Object>{},
    'timings': {'send': 0, 'wait': durationMilliseconds, 'receive': 0},
    'comment': ?_commentFor(call),
  };
}

/// The screen that made [call], any fault the chaos injected and the mock
/// that answered it.
String? _commentFor(DebugNetworkCall call) {
  final notes = [
    if (call.screenLocation case final screen?) 'Screen: $screen',
    if (call.injectedFault case final fault?) 'Injected: $fault',
    if (call.mock case final mock?) 'Mock: $mock',
  ];
  return notes.isEmpty ? null : notes.join('; ');
}

List<Map<String, String>> _headersOf(Map<String, String> headers) => [
  for (final header in headers.entries)
    {'name': header.key, 'value': header.value},
];

/// The `content-type` sent, else JSON for a body kept as JSON (or none) and
/// plain text for one kept as text.
String _mimeTypeOf(Map<String, String> headers, Object? body) {
  for (final header in headers.entries) {
    if (header.key.toLowerCase() == 'content-type') return header.value;
  }
  return body is String ? 'text/plain' : 'application/json';
}

String _bodyText(Object? body) => body is String ? body : jsonEncode(body);
