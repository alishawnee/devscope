import 'dart:io';

import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_bru_parser.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';

/// Reads a Bruno collection folder: each request with saved examples is
/// an endpoint, each example a response named by its title.
///
/// By default only folders named like `00 API reference` are read (the
/// reference requests carrying examples); [folder] picks one folder,
/// [all] reads every request. [environment] names
/// `environments/<name>.bru`, whose `vars` replace `{{var}}`s.
final class DevMockBrunoImporter {
  /// An importer of the collection at [collection].
  const DevMockBrunoImporter(
    this.collection, {
    this.folder,
    this.all = false,
    this.environment,
  });

  /// The collection folder (holding bruno.json).
  final Directory collection;

  /// Only requests under this folder (relative to the collection).
  final String? folder;

  /// Every request, not only reference folders.
  final bool all;

  /// The environment whose variables are used.
  final String? environment;

  static const Set<String> _methods = {
    'get', 'post', 'put', 'patch', 'delete', 'options', 'head', 'trace', //
  };

  static final RegExp _referenceFolder = RegExp(
    r'api[ _\-]*reference',
    caseSensitive: false,
  );

  /// Reads the collection.
  DevMockImportBatch read() {
    if (!collection.existsSync()) {
      throw DevMockImportException(
        'No folder at ${collection.path}. Pass the Bruno collection folder '
        '(the one holding bruno.json).',
      );
    }
    final notes = <String>[];
    if (!File('${collection.path}/bruno.json').existsSync()) {
      notes.add(
        'No bruno.json in ${collection.path}: is it a Bruno collection '
        'folder? Reading its .bru files anyway.',
      );
    }
    final variables = _environment();

    final files = <String, File>{};
    for (final entity in collection.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.bru')) continue;
      final relative = devMockRelativePath(collection.path, entity.path);
      final parts = relative.split('/');
      if (parts.any((part) => part.startsWith('.') || part == 'node_modules')) {
        continue;
      }
      if (parts.first == 'environments') continue;
      if (parts.last == 'collection.bru' || parts.last == 'folder.bru') {
        continue;
      }
      files[relative] = entity;
    }
    final paths = files.keys.toList()..sort();

    final String? prefix;
    final picked = folder;
    if (picked != null) {
      prefix = '${picked.replaceAll(RegExp(r'/+$'), '')}/';
      if (!paths.any((path) => path.startsWith(prefix!))) {
        throw DevMockImportException(
          'No .bru requests under "$picked" in the collection. Folders: '
          '${_topFolders(paths).join(', ')}.',
        );
      }
    } else {
      prefix = null;
    }
    final referenceFolders = _topFolders(
      paths,
    ).where(_referenceFolder.hasMatch).toSet();
    if (picked == null && !all && referenceFolders.isEmpty) {
      notes.add(
        'No "API reference" folder found: every request was read. Use '
        '--folder to pick one.',
      );
    }

    final endpoints = <DevMockImportedEndpoint>[];
    var ignored = 0;
    var withoutExamples = 0;
    for (final path in paths) {
      final parts = path.split('/');
      List<String> idParts;
      if (prefix != null) {
        if (!path.startsWith(prefix)) {
          ignored++;
          continue;
        }
        idParts = path.substring(prefix.length).split('/');
      } else if (!all && referenceFolders.isNotEmpty) {
        if (parts.length < 2 || !referenceFolders.contains(parts.first)) {
          ignored++;
          continue;
        }
        idParts = parts.sublist(1);
      } else {
        idParts = parts;
      }
      final endpoint = _request(
        files[path]!.readAsStringSync(),
        path,
        idParts,
        variables,
        notes,
      );
      if (endpoint == null) continue;
      if (endpoint.responses.isEmpty) {
        withoutExamples++;
        continue;
      }
      endpoints.add(endpoint);
    }
    if (ignored > 0) {
      notes.add(
        'Left out $ignored requests outside the reference folder (--all '
        'reads them).',
      );
    }
    if (withoutExamples > 0) {
      notes.add(
        'Left out $withoutExamples requests without saved examples: save a '
        'response as an example in Bruno to import it.',
      );
    }
    return DevMockImportBatch(
      format: 'bruno',
      source: collection.path,
      endpoints: endpoints,
      notes: notes,
      environment: variables,
    );
  }

  static List<String> _topFolders(List<String> paths) => {
    for (final path in paths)
      if (path.contains('/')) path.split('/').first,
  }.toList()..sort();

  Map<String, String> _environment() {
    final name = environment;
    if (name == null) return const {};
    final file = File(
      '${collection.path}/environments/'
      '${name.endsWith('.bru') ? name : '$name.bru'}',
    );
    if (!file.existsSync()) {
      final folder = Directory('${collection.path}/environments');
      final names = folder.existsSync()
          ? [
              for (final entity in folder.listSync())
                if (entity.path.endsWith('.bru'))
                  devMockRelativePath(
                    folder.path,
                    entity.path,
                  ).replaceAll('.bru', ''),
            ]
          : const <String>[];
      throw DevMockImportException(
        'No environment "$name" in the collection'
        '${names.isEmpty ? '' : ' (found: ${names.join(', ')})'}.',
      );
    }
    final blocks = DevMockBruParser.blocks(file.readAsStringSync());
    final vars = DevMockBruParser.block(blocks, 'vars');
    return vars == null ? const {} : DevMockBruParser.dictionary(vars.lines);
  }

  DevMockImportedEndpoint? _request(
    String content,
    String path,
    List<String> idParts,
    Map<String, String> variables,
    List<String> notes,
  ) {
    final blocks = DevMockBruParser.blocks(content);
    final meta = DevMockBruParser.dictionary(
      DevMockBruParser.block(blocks, 'meta')?.lines ?? const [],
    );
    final type = meta['type'] ?? 'http';
    if (type != 'http' && type != 'graphql') {
      notes.add('Left out $path: $type requests are not HTTP endpoints.');
      return null;
    }
    DevMockBruBlock? request;
    for (final block in blocks) {
      if (_methods.contains(block.name)) {
        request = block;
        break;
      }
    }
    if (request == null) {
      notes.add('Left out $path: no HTTP method block (get { … }).');
      return null;
    }
    final url = DevMockBruParser.dictionary(request.lines)['url'] ?? '';
    final routePath = DevMockImportPaths.pathOf(url, variables: variables);
    final fileName = idParts.last.replaceAll(RegExp(r'\.bru$'), '');
    final responses = <DevMockImportedResponse>[];
    var count = 0;
    for (final block in blocks) {
      if (block.name != 'example') continue;
      count++;
      final example = DevMockBruParser.nest(block.lines);
      responses.add(_response(example, count, variables));
    }
    return DevMockImportedEndpoint(
      method: request.name.toUpperCase(),
      path: routePath,
      idHint: DevMockImportPaths.id([
        ...idParts.sublist(0, idParts.length - 1),
        meta['name'] ?? fileName,
      ], fallback: fileName),
      responses: responses,
      description: meta['name'],
      source: path,
    );
  }

  DevMockImportedResponse _response(
    Map<String, Object> example,
    int index,
    Map<String, String> variables,
  ) {
    final response = example['response'];
    final parts = response is Map<String, Object>
        ? response
        : const <String, Object>{};
    final status = parts['status'];
    final code = status is Map<String, Object>
        ? int.tryParse('${status['code'] ?? ''}')
        : int.tryParse('${status ?? ''}');
    final headers = parts['headers'];
    final body = parts['body'];
    Object? value;
    if (body is Map<String, Object>) {
      final content = _substitute('${body['content'] ?? ''}', variables);
      final type = '${body['type'] ?? ''}'.toLowerCase();
      value = content.isEmpty ? null : _decode(content, json: type == 'json');
    } else if (body is String && body.isNotEmpty) {
      value = _decode(_substitute(body, variables), json: true);
    }
    return DevMockImportedResponse(
      name: '${example['name'] ?? 'example $index'}',
      status: code == null || code < 100 || code > 599 ? 200 : code,
      headers: headers is Map<String, Object>
          ? {
              for (final entry in headers.entries)
                if (entry.value is String) entry.key: entry.value as String,
            }
          : const {},
      body: value,
      description: switch (example['description']) {
        final String text when text.isNotEmpty => text,
        _ => null,
      },
    );
  }

  static String _substitute(String text, Map<String, String> variables) =>
      variables.isEmpty
      ? text
      : text.replaceAllMapped(
          RegExp(r'\{\{\s*([^{}\s]+)\s*\}\}'),
          (match) => variables[match.group(1)] ?? match.group(0)!,
        );

  static Object? _decode(String text, {required bool json}) {
    final trimmed = text.trim();
    if (json || trimmed.startsWith('{') || trimmed.startsWith('[')) {
      final decoded = devMockBodyOfJson(trimmed);
      return decoded == null ? text : decoded.value;
    }
    return text;
  }
}
