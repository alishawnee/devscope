import 'dart:io';
import 'dart:math';

import 'package:devscope/dev_mocks.dart';

/// The fixed time of every engine in the mock tests.
final DateTime testNow = DateTime.utc(2026, 1, 2, 3, 4, 5);

/// Every file under [path], by path relative to it.
Map<String, String> readMocksFolder(String path) {
  final folder = Directory(path);
  final prefix = folder.path.endsWith('/') ? folder.path : '${folder.path}/';
  return {
    for (final entity in folder.listSync(recursive: true))
      if (entity is File)
        entity.path.substring(prefix.length).replaceAll(r'\', '/'): entity
            .readAsStringSync(),
  };
}

/// The fake shop API of example/mocks.
DevMockSet loadExampleMocks() =>
    DevMockSet.load(readMocksFolder('example/mocks'));

/// An engine over [set] with a fixed clock and seed.
DevMockEngine testEngine(
  DevMockSet set, {
  int seed = 1,
  DevMockUnmatched? unmatched,
}) => DevMockEngine(
  set,
  clock: () => testNow,
  random: Random(seed),
  unmatched: unmatched,
);

/// A set of dev_mocks.yaml ([manifest]) and endpoint files ([endpoints]:
/// name under endpoints/ to YAML), plus [extra] files.
DevMockSet mockSetOf(
  Map<String, String> endpoints, {
  String manifest = 'version: 1\n',
  Map<String, String> extra = const {},
}) => DevMockSet.load({
  'dev_mocks.yaml': manifest,
  for (final entry in endpoints.entries) 'endpoints/${entry.key}': entry.value,
  ...extra,
});

/// A POST of the JSON [body] to [path].
DevMockRequest postJson(String path, Object? body) => DevMockRequest(
  method: 'POST',
  path: path,
  headers: const {'Content-Type': 'application/json'},
  body: body,
);

/// A GET of [uri] (path and query).
DevMockRequest get(String uri, {Map<String, String> headers = const {}}) =>
    DevMockRequest.fromUri('GET', Uri.parse(uri), headers: headers);
