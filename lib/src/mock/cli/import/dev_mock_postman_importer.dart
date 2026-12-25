import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';

/// Reads a Postman collection (v2.1, also v2.0): each request with saved
/// responses is an endpoint, each saved response a response.
///
/// Collection `variable`s and the `values` of an environment export
/// ([environmentFile]) replace `{{var}}`s; [folder] keeps one folder.
final class DevMockPostmanImporter {
  /// An importer of [file].
  const DevMockPostmanImporter(this.file, {this.environmentFile, this.folder});

  /// The collection export (`*.postman_collection.json`).
  final File file;

  /// An environment export (`*.postman_environment.json`).
  final File? environmentFile;

  /// Only requests under this folder name (or `a/b` path).
  final String? folder;

  /// Reads the collection.
  DevMockImportBatch read() {
    final json = _readJson(file, 'collection');
    final info = json['info'];
    final schema = info is Map ? '${info['schema'] ?? ''}' : '';
    if (!schema.contains('/v2.')) {
      throw DevMockImportException(
        '${file.path} is not a Postman v2 collection. In Postman, export '
        'the collection as "Collection v2.1".',
      );
    }
    final variables = <String, String>{};
    for (final variable in _list(json['variable'])) {
      if (variable is Map && variable['key'] != null) {
        variables['${variable['key']}'] = '${variable['value'] ?? ''}';
      }
    }
    final environmentValues = <String, String>{};
    final environment = environmentFile;
    if (environment != null) {
      final env = _readJson(environment, 'environment');
      for (final value in _list(env['values'])) {
        if (value is Map && value['key'] != null && value['enabled'] != false) {
          environmentValues['${value['key']}'] = '${value['value'] ?? ''}';
        }
      }
      variables.addAll(environmentValues);
    }

    final notes = <String>[];
    final endpoints = <DevMockImportedEndpoint>[];
    var withoutResponses = 0;
    var found = folder == null;
    void walk(List<Object?> items, List<String> folders) {
      for (final item in items) {
        if (item is! Map) continue;
        final name = '${item['name'] ?? ''}';
        if (item['item'] is List) {
          walk(item['item'] as List<Object?>, [...folders, name]);
          continue;
        }
        final wanted = folder;
        if (wanted != null) {
          final path = folders.join('/');
          if (path != wanted && !path.startsWith('$wanted/')) continue;
          found = true;
        }
        final endpoint = _endpoint(item, folders, name, variables);
        if (endpoint == null) continue;
        if (endpoint.responses.isEmpty) {
          withoutResponses++;
          continue;
        }
        endpoints.add(endpoint);
      }
    }

    walk(_list(json['item']), const []);
    if (!found) {
      throw DevMockImportException('No folder "$folder" in the collection.');
    }
    if (withoutResponses > 0) {
      notes.add(
        'Left out $withoutResponses requests without saved responses: in '
        'Postman, send the request and "Save Response" (as an example).',
      );
    }
    return DevMockImportBatch(
      format: 'postman',
      source: file.path,
      endpoints: endpoints,
      notes: notes,
      environment: environmentValues,
    );
  }

  static Map<Object?, Object?> _readJson(File file, String what) {
    if (!file.existsSync()) {
      throw DevMockImportException('No $what file at ${file.path}.');
    }
    try {
      final json = jsonDecode(file.readAsStringSync());
      if (json is Map) return json;
    } on FormatException catch (error) {
      throw DevMockImportException(
        '${file.path} is not valid JSON: ${error.message}.',
      );
    }
    throw DevMockImportException('${file.path} is not a Postman $what.');
  }

  static List<Object?> _list(Object? value) =>
      value is List ? value.cast<Object?>() : const [];

  DevMockImportedEndpoint? _endpoint(
    Map<Object?, Object?> item,
    List<String> folders,
    String name,
    Map<String, String> variables,
  ) {
    final request = item['request'];
    final String method;
    final String path;
    if (request is String) {
      method = 'GET';
      path = DevMockImportPaths.pathOf(request, variables: variables);
    } else if (request is Map) {
      method = '${request['method'] ?? 'GET'}'.toUpperCase();
      path = _path(request['url'], variables);
    } else {
      return null;
    }
    final responses = <DevMockImportedResponse>[];
    for (final (index, response) in _list(item['response']).indexed) {
      if (response is! Map) continue;
      final code = response['code'];
      final status = code is int ? code : int.tryParse('${code ?? ''}');
      final headers = <String, String>{};
      for (final header in _list(response['header'])) {
        if (header is Map && header['key'] != null) {
          headers['${header['key']}'] = '${header['value'] ?? ''}';
        }
      }
      final language = '${response['_postman_previewlanguage'] ?? ''}';
      final body = response['body'];
      responses.add(
        DevMockImportedResponse(
          name: '${response['name'] ?? 'response ${index + 1}'}',
          status: status == null || status < 100 || status > 599 ? 200 : status,
          headers: headers,
          body: body is String && body.isNotEmpty
              ? _decode(body, json: language == 'json')
              : null,
        ),
      );
    }
    return DevMockImportedEndpoint(
      method: method,
      path: path,
      idHint: DevMockImportPaths.id([...folders, name], fallback: name),
      responses: responses,
      description: name.isEmpty ? null : name,
      source: [...folders, name].join('/'),
    );
  }

  static String _path(Object? url, Map<String, String> variables) {
    if (url is String) {
      return DevMockImportPaths.pathOf(url, variables: variables);
    }
    if (url is! Map) return '/';
    final segments = url['path'];
    if (segments is List) {
      final joined = [
        for (final segment in segments)
          segment is Map ? '${segment['value'] ?? ''}' : '$segment',
      ].join('/');
      return DevMockImportPaths.pathOf('/$joined', variables: variables);
    }
    return DevMockImportPaths.pathOf(
      '${url['raw'] ?? '/'}',
      variables: variables,
    );
  }

  static Object? _decode(String text, {required bool json}) {
    final trimmed = text.trim();
    if (json || trimmed.startsWith('{') || trimmed.startsWith('[')) {
      final decoded = devMockBodyOfJson(trimmed);
      return decoded == null ? text : decoded.value;
    }
    return text;
  }
}
