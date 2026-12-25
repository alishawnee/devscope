import 'dart:io';

import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';
import 'package:yaml/yaml.dart';

/// Reads an OpenAPI 3.0 or 3.1 document (YAML or JSON): each operation is
/// an endpoint, each documented response a response.
///
/// Bodies come from `examples` (one response each), `example`, the
/// schema's `example`/`examples`, or, when there is none, a minimal value
/// generated from the schema. `$ref`s inside the document are followed.
final class DevMockOpenApiImporter {
  /// An importer of [file].
  const DevMockOpenApiImporter(this.file);

  /// The OpenAPI document.
  final File file;

  static const List<String> _methods = [
    'get', 'put', 'post', 'delete', 'options', 'head', 'patch', 'trace', //
  ];

  /// Reads the document.
  DevMockImportBatch read() {
    if (!file.existsSync()) {
      throw DevMockImportException('No OpenAPI file at ${file.path}.');
    }
    final Object? document;
    try {
      document = plainYaml(loadYaml(file.readAsStringSync()));
    } on YamlException catch (error) {
      throw DevMockImportException(
        '${file.path} is not valid YAML or JSON: ${error.message}.',
      );
    }
    if (document is! Map<String, Object?>) {
      throw DevMockImportException('${file.path} is not an OpenAPI document.');
    }
    final version = '${document['openapi'] ?? ''}';
    if (!version.startsWith('3.')) {
      throw DevMockImportException(
        document['swagger'] != null
            ? '${file.path} is Swagger 2. Convert it to OpenAPI 3 first '
                  '(e.g. with swagger2openapi or editor.swagger.io).'
            : '${file.path} has no `openapi: 3.x` version.',
      );
    }
    final reader = _Reader(document);
    final notes = <String>[];
    final servers = document['servers'];
    if (servers is List && servers.isNotEmpty && servers.first is Map) {
      final url = '${(servers.first as Map)['url'] ?? ''}';
      final path = DevMockImportPaths.pathOf(url);
      if (path != '/') {
        notes.add(
          'The server URL has the path $path: set `basePath: $path` in '
          'dev_mocks.yaml if the app calls it.',
        );
      }
    }

    final endpoints = <DevMockImportedEndpoint>[];
    final paths = document['paths'];
    if (paths is Map<String, Object?>) {
      for (final pathEntry in paths.entries) {
        final item = reader.resolve(pathEntry.value);
        if (item is! Map<String, Object?>) continue;
        for (final method in _methods) {
          final operation = item[method];
          if (operation is! Map<String, Object?>) continue;
          endpoints.add(
            _endpoint(reader, pathEntry.key, method, operation, notes),
          );
        }
      }
    }
    if (endpoints.isEmpty) notes.add('The document has no operations.');
    for (final ref in reader.unread) {
      notes.add(
        'The \$ref "$ref" was not found in the file: what it describes is '
        'left empty (\$ref to other files is not read).',
      );
    }
    return DevMockImportBatch(
      format: 'openapi',
      source: file.path,
      endpoints: [
        for (final endpoint in endpoints)
          if (endpoint.responses.isNotEmpty) endpoint,
      ],
      notes: notes,
    );
  }

  DevMockImportedEndpoint _endpoint(
    _Reader reader,
    String path,
    String method,
    Map<String, Object?> operation,
    List<String> notes,
  ) {
    final routePath = DevMockImportPaths.pathOf(path);
    final operationId = operation['operationId'];
    final tags = operation['tags'];
    final idHint = operationId is String && operationId.isNotEmpty
        ? DevMockImportPaths.id([
            if (tags is List && tags.isNotEmpty) '${tags.first}',
            operationId,
          ], fallback: operationId)
        : DevMockImportPaths.idForRoute(method.toUpperCase(), routePath);
    final responses = <({int status, DevMockImportedResponse response})>[];
    final documented = operation['responses'];
    if (documented is Map<String, Object?>) {
      for (final entry in documented.entries) {
        final status = _status(entry.key);
        if (status == null) continue;
        final response = reader.resolve(entry.value);
        if (response is! Map<String, Object?>) continue;
        final base = entry.key == 'default'
            ? 'default'
            : DevMockImportPaths.statusName(status);
        final description = response['description'] is String
            ? response['description'] as String
            : null;
        final headers = _headers(reader, response['headers']);
        final media = _media(response['content']);
        if (media == null) {
          responses.add((
            status: status,
            response: DevMockImportedResponse(
              name: base,
              status: status,
              headers: headers,
              description: description,
            ),
          ));
          continue;
        }
        final (:type, :value) = media;
        final withType = {...headers, 'Content-Type': type};
        final isJson = type.toLowerCase().contains('json');
        final examples = value['examples'];
        if (examples is Map<String, Object?> && examples.isNotEmpty) {
          for (final example in examples.entries) {
            final resolved = reader.resolve(example.value);
            if (resolved is! Map<String, Object?>) continue;
            if (!resolved.containsKey('value')) {
              notes.add(
                '$method $path: example "${example.key}" has no inline value '
                '(externalValue is not read).',
              );
              continue;
            }
            final key = DevMockImportPaths.slug(example.key);
            responses.add((
              status: status,
              response: DevMockImportedResponse(
                name: key.isEmpty || key == base ? base : '${base}_$key',
                status: status,
                headers: withType,
                body: isJson
                    ? devMockJsonExample(resolved['value'])
                    : resolved['value'],
                description: resolved['summary'] is String
                    ? resolved['summary'] as String
                    : description,
              ),
            ));
          }
          continue;
        }
        Object? body;
        if (value.containsKey('example')) {
          body = value['example'];
        } else {
          final schema = reader.resolve(value['schema']);
          body = schema == null ? null : reader.sampleOf(schema);
        }
        responses.add((
          status: status,
          response: DevMockImportedResponse(
            name: base,
            status: status,
            headers: withType,
            body: isJson ? devMockJsonExample(body) : body,
            description: description,
          ),
        ));
      }
    }
    // Success first: with no `when`, the first response answers.
    final ordered = [...responses]
      ..sort((a, b) => _rank(a.status).compareTo(_rank(b.status)));
    final summary = operation['summary'];
    return DevMockImportedEndpoint(
      method: method.toUpperCase(),
      path: routePath,
      idHint: idHint,
      responses: [for (final entry in ordered) entry.response],
      description: summary is String ? summary : null,
      source: '${method.toUpperCase()} $path',
    );
  }

  static int _rank(int status) => status >= 200 && status < 300 ? 0 : 1;

  static int? _status(String key) {
    if (key == 'default') return 500;
    final exact = int.tryParse(key);
    if (exact != null) return exact >= 100 && exact <= 599 ? exact : null;
    final range = RegExp(r'^([1-5])XX$', caseSensitive: false).firstMatch(key);
    return range == null ? null : int.parse(range.group(1)!) * 100;
  }

  static ({String type, Map<String, Object?> value})? _media(Object? content) {
    if (content is! Map<String, Object?> || content.isEmpty) return null;
    MapEntry<String, Object?>? picked;
    for (final entry in content.entries) {
      if (entry.key.contains('json')) {
        picked = entry;
        break;
      }
    }
    picked ??= content.entries.first;
    final value = picked.value;
    return (
      type: picked.key,
      value: value is Map<String, Object?> ? value : const {},
    );
  }

  static Map<String, String> _headers(_Reader reader, Object? headers) {
    final result = <String, String>{};
    if (headers is! Map<String, Object?>) return result;
    for (final entry in headers.entries) {
      final header = reader.resolve(entry.value);
      if (header is! Map<String, Object?>) continue;
      final schema = reader.resolve(header['schema']);
      final example =
          header['example'] ??
          (schema is Map<String, Object?> ? schema['example'] : null);
      if (example != null) result[entry.key] = '$example';
    }
    return result;
  }

  /// [node] (from package:yaml) as plain maps (with String keys), lists
  /// and scalars.
  static Object? plainYaml(Object? node) => switch (node) {
    final YamlMap map => <String, Object?>{
      for (final entry in map.entries) '${entry.key}': plainYaml(entry.value),
    },
    final YamlList list => [for (final item in list) plainYaml(item)],
    final YamlScalar scalar => scalar.value,
    _ => node,
  };
}

final class _Reader {
  _Reader(this.document);

  final Map<String, Object?> document;

  /// Every `$ref` that leads nowhere in [document]: another file, or a name
  /// it does not have.
  final Set<String> unread = {};

  /// How deep a sample goes. A `$ref` to a schema around it stops earlier;
  /// this bounds a schema nested without end by hand.
  static const int _maxDepth = 32;

  /// How many schemas one sample reads: schemas that share others many
  /// times over would grow without end.
  static const int _maxSchemas = 5000;

  int _sampled = 0;

  /// A small value of [schema], as [sample].
  Object? sampleOf(Object? schema) {
    _sampled = 0;
    return sample(schema, 0, {});
  }

  /// [value], or what its `$ref` points to (inside the document).
  Object? resolve(Object? value, [int depth = 0]) {
    if (value is! Map<String, Object?> || depth > _maxDepth) return value;
    final ref = value[r'$ref'];
    if (ref is! String) return value;
    if (!ref.startsWith('#/')) {
      unread.add(ref);
      return value;
    }
    Object? target = document;
    for (final part in ref.substring(2).split('/')) {
      target = _childOf(target, part);
      if (target == null) {
        unread.add(ref);
        return null;
      }
    }
    return resolve(target, depth + 1);
  }

  /// What [part] of a `$ref` names in [parent]: a key, written as it is or
  /// percent-encoded (`Card%20Type`, `~1users~1%7Bid%7D`), or a place in a
  /// list.
  static Object? _childOf(Object? parent, String part) {
    if (parent is List) {
      final index = int.tryParse(part);
      return index != null && index >= 0 && index < parent.length
          ? parent[index]
          : null;
    }
    if (parent is! Map<String, Object?>) return null;
    final key = _unescaped(part);
    if (parent.containsKey(key) || !part.contains('%')) return parent[key];
    try {
      return parent[_unescaped(Uri.decodeComponent(part))];
    } on ArgumentError {
      return null;
    } on FormatException {
      return null;
    }
  }

  static String _unescaped(String part) =>
      part.replaceAll('~1', '/').replaceAll('~0', '~');

  /// A small value of [schema]: its example, else built from its type.
  Object? sample(Object? schema, int depth, Set<String> refs) {
    if (schema is! Map<String, Object?> || depth > _maxDepth) return null;
    if (++_sampled > _maxSchemas) return null;
    final ref = schema[r'$ref'];
    if (ref is String) {
      if (!refs.add(ref)) return null;
      final value = sample(resolve(schema), depth + 1, refs);
      refs.remove(ref);
      return value;
    }
    if (schema.containsKey('example')) return schema['example'];
    final examples = schema['examples'];
    if (examples is List && examples.isNotEmpty) return examples.first;
    if (schema.containsKey('default')) return schema['default'];
    if (schema.containsKey('const')) return schema['const'];
    final values = schema['enum'];
    if (values is List && values.isNotEmpty) return values.first;
    final allOf = schema['allOf'];
    if (allOf is List) {
      // The parts, then what the schema says itself next to `allOf`. Objects
      // are merged; for a single value (an enum under `allOf`) the first
      // part that gives one is it.
      final own = {...schema}..remove('allOf');
      Object? merged;
      for (final part in [...allOf, own]) {
        final value = sample(part, depth + 1, refs);
        if (value is Map<String, Object?> && merged is Map<String, Object?>) {
          merged = {...merged, ...value};
        } else {
          merged ??= value;
        }
      }
      return merged;
    }
    for (final key in ['oneOf', 'anyOf']) {
      final options = schema[key];
      if (options is List && options.isNotEmpty) {
        return sample(options.first, depth + 1, refs);
      }
    }
    var type = schema['type'];
    if (type is List) {
      type = type.firstWhere((t) => t != 'null', orElse: () => 'null');
    }
    if (type == null && schema['properties'] is Map) type = 'object';
    switch (type) {
      case 'object':
        final properties = schema['properties'];
        return <String, Object?>{
          if (properties is Map<String, Object?>)
            for (final property in properties.entries)
              property.key: sample(property.value, depth + 1, refs),
        };
      case 'array':
        final item = sample(schema['items'], depth + 1, refs);
        return item == null ? <Object?>[] : [item];
      case 'integer':
        return 0;
      case 'number':
        return 0.0;
      case 'boolean':
        return false;
      case 'string':
        return switch (schema['format']) {
          'date-time' => '2026-01-01T00:00:00Z',
          'date' => '2026-01-01',
          'email' => 'user@example.com',
          'uuid' => '00000000-0000-4000-8000-000000000000',
          'uri' || 'url' => 'https://example.com',
          _ => 'string',
        };
    }
    return null;
  }
}
