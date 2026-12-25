import 'dart:convert';

import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/replay/debug_network_resender.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';

/// A mock endpoint file: its [name] and YAML [content].
typedef DebugNetworkMockFile = ({String name, String content});

/// [call]'s answer as an endpoint file for the app's `mocks/endpoints/`
/// folder, or null when there is nothing to answer with: no status yet, or
/// a body kept only in part (binary, too long).
///
/// The values are the masked ones. Ids and masked parts of the path become
/// parameters, as in `mock import har`.
DebugNetworkMockFile? debugMockFileFor(DebugNetworkCall call) {
  final status = call.statusCode;
  final body = call.responseBody;
  if (status == null || DebugHttpRedactor.isDescribedOnly(body)) return null;

  final path = _mockPathOf(call.path);
  final id = DevMockImportPaths.idForRoute(call.method, path);
  final contentType = call.responseHeaders.entries
      .where((header) => header.key.toLowerCase() == 'content-type')
      .firstOrNull;
  final endpoint = DevMockEndpoint(
    id: id,
    request: DevMockRoute(methods: [call.method], path: path),
    responses: [
      DevMockResponse(
        name: DevMockImportPaths.statusName(status),
        status: status,
        // A JSON body gets its content type from the mocks.
        headers: {
          if (body is String && contentType != null)
            contentType.key: contentType.value,
        },
        // Shown decoded in the inspector: a JSON string gets its quotes back.
        body: body == ''
            ? null
            : body is String &&
                  (contentType?.value.toLowerCase().contains('json') ?? false)
            ? jsonEncode(body)
            : body,
        // Recorded text is never a live template.
        template: _holdsTags(body) ? false : null,
      ),
    ],
  );
  return (
    name: '$id.yaml',
    content:
        '# Saved from the Network inspector. Personal data is masked:\n'
        '# replace `****` and `(redacted)` with made-up values.\n'
        '${endpoint.toYaml()}',
  );
}

bool _holdsTags(Object? value) => switch (value) {
  final String text => text.contains('{{'),
  final Map<Object?, Object?> map => map.values.any(_holdsTags),
  final List<Object?> list => list.any(_holdsTags),
  _ => false,
};

/// [path] with ids, masked values and escaped text as parameters.
String _mockPathOf(String path) {
  var count = 0;
  final segments = [
    for (final segment in path.split('/'))
      if (segment.contains('%') || DebugNetworkResender.containsMask(segment))
        '{value${++count == 1 ? '' : count}}'
      else
        segment,
  ];
  return DevMockImportPaths.generalize(
    DevMockImportPaths.pathOf(segments.join('/')),
  );
}
