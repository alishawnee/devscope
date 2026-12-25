import 'dart:convert';

import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';

/// [call] as a `curl` command. Its values are the masked ones, so a token or
/// PIN shows as `(redacted)` and must be filled in before running it. A form
/// data, binary or truncated body (or a JSON body with cut values) was not
/// kept whole, so it is left out with a one-line note.
String debugCurlCommandFor(DebugNetworkCall call) {
  // `-X HEAD` makes curl wait for a body that never comes.
  final method = call.method.toUpperCase() == 'HEAD'
      ? const ['--head']
      : ['-X', call.method];
  final parts = <String>['curl', ...method, _quoted(call.url)];
  for (final header in call.requestHeaders.entries) {
    // curl counts the body itself: masked, or with its secrets filled in, it
    // is not as long as the one sent.
    if (header.key.toLowerCase() == 'content-length') continue;
    parts.addAll(['-H', _quoted('${header.key}: ${header.value}')]);
  }
  final body = call.requestBody;
  if (DebugHttpRedactor.isDescribedOnly(body)) {
    // One comment line: a kept prefix may hold line breaks, and a shell
    // would run the lines after the first.
    final description = body is String ? body : _truncatedJsonNote;
    final note = description.replaceAll(RegExp(r'[\r\n]+'), ' ');
    return '${parts.join(' ')}\n# Body not kept: $note';
  }
  if (body != null) {
    final bodyText = body is String ? body : jsonEncode(body);
    parts.addAll(['--data-raw', _quoted(bodyText)]);
  }
  return parts.join(' ');
}

/// The note for a JSON body whose values or items were cut.
const String _truncatedJsonNote = '(JSON, truncated)';

/// Single-quotes [value] for a POSIX shell.
String _quoted(String value) => "'${value.replaceAll("'", r"'\''")}'";
