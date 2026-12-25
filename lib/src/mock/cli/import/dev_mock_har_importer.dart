import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';

/// One request and its response seen on the wire: a HAR entry or a call
/// through `mock record`.
final class DevMockRecordedExchange {
  /// A [method] call to [url] answered [status].
  const DevMockRecordedExchange({
    required this.method,
    required this.url,
    required this.status,
    this.headers = const {},
    this.body,
    this.mimeType = '',
  });

  /// The method, upper case.
  final String method;

  /// The full URL.
  final Uri url;

  /// The response status.
  final int status;

  /// Response headers.
  final Map<String, String> headers;

  /// The response body as text, or null when there was none (or it was
  /// binary).
  final String? body;

  /// The response's content type.
  final String mimeType;
}

/// Turns recorded traffic into endpoints: ids in paths (numbers, UUIDs)
/// become `{id}` parameters unless [keepIds], identical answers are kept
/// once, and responses are named by status.
DevMockImportBatch devMockBatchFromExchanges(
  List<DevMockRecordedExchange> exchanges, {
  required String format,
  required String source,
  bool keepIds = false,
  List<String> notes = const [],
}) {
  final byRoute = <String, List<DevMockRecordedExchange>>{};
  var generalized = 0;
  for (final exchange in exchanges) {
    final raw = DevMockImportPaths.pathOf(exchange.url.path);
    final path = keepIds ? raw : DevMockImportPaths.generalize(raw);
    if (path != raw) generalized++;
    byRoute.putIfAbsent('${exchange.method} $path', () => []).add(exchange);
  }
  final endpoints = <DevMockImportedEndpoint>[];
  final mixed = <String>[];
  for (final entry in byRoute.entries) {
    final hosts = {for (final exchange in entry.value) exchange.url.host};
    if (hosts.length > 1) {
      mixed.add(
        '${entry.key} was answered by ${hosts.join(' and ')}: their answers '
        'are in one mock. Use --host to read one.',
      );
    }
    final space = entry.key.indexOf(' ');
    final method = entry.key.substring(0, space);
    final path = entry.key.substring(space + 1);
    final responses = <DevMockImportedResponse>[];
    for (final exchange in entry.value) {
      final text = exchange.body;
      Object? body;
      if (text != null && text.isNotEmpty) {
        body = text;
        final trimmed = text.trim();
        if (exchange.mimeType.contains('json') ||
            trimmed.startsWith('{') ||
            trimmed.startsWith('[')) {
          final decoded = devMockBodyOfJson(trimmed);
          body = decoded == null ? text : decoded.value;
        }
      }
      responses.add(
        DevMockImportedResponse(
          name: DevMockImportPaths.statusName(exchange.status),
          status: exchange.status,
          headers: exchange.headers,
          body: body,
        ),
      );
    }
    endpoints.add(
      DevMockImportedEndpoint(
        method: method,
        path: path,
        idHint: DevMockImportPaths.idForRoute(method, path),
        responses: responses,
        source: '$method ${entry.value.first.url.path}',
      ),
    );
  }
  return DevMockImportBatch(
    format: format,
    source: source,
    endpoints: endpoints,
    notes: [
      ...notes,
      ...mixed,
      if (generalized > 0)
        'Turned ids in $generalized recorded paths into {id} parameters '
            '(--keep-ids keeps them).',
    ],
  );
}

/// Reads a HAR 1.2 file (a browser's or the kit's own network export):
/// each entry is a call; see [devMockBatchFromExchanges].
///
/// Only calls to [host] are read when it is given; images, fonts, styles
/// and scripts are left out.
final class DevMockHarImporter {
  /// An importer of [file].
  const DevMockHarImporter(this.file, {this.host, this.keepIds = false});

  /// The HAR file.
  final File file;

  /// Only calls to this host.
  final String? host;

  /// Whether ids in paths are kept as they are.
  final bool keepIds;

  static final RegExp _assets = RegExp(
    r'^(image|font|audio|video)/|css|javascript|ecmascript|wasm',
  );

  /// Reads the file.
  DevMockImportBatch read() {
    if (!file.existsSync()) {
      throw DevMockImportException('No HAR file at ${file.path}.');
    }
    final Object? json;
    try {
      json = jsonDecode(file.readAsStringSync());
    } on FormatException catch (error) {
      throw DevMockImportException(
        '${file.path} is not valid JSON: ${error.message}.',
      );
    }
    final log = json is Map ? json['log'] : null;
    final entries = log is Map ? log['entries'] : null;
    if (entries is! List) {
      throw DevMockImportException(
        '${file.path} is not a HAR file (no log.entries).',
      );
    }
    final exchanges = <DevMockRecordedExchange>[];
    var otherHosts = 0;
    var assets = 0;
    var binary = 0;
    for (final entry in entries) {
      if (entry is! Map) continue;
      final request = entry['request'];
      final response = entry['response'];
      if (request is! Map || response is! Map) continue;
      final url = Uri.tryParse('${request['url'] ?? ''}');
      if (url == null) continue;
      final wanted = host?.toLowerCase();
      if (wanted != null &&
          url.host != wanted &&
          '${url.host}:${url.port}' != wanted) {
        otherHosts++;
        continue;
      }
      final content = response['content'];
      final mimeType = content is Map ? '${content['mimeType'] ?? ''}' : '';
      if (_assets.hasMatch(mimeType)) {
        assets++;
        continue;
      }
      String? text = content is Map && content['text'] is String
          ? content['text'] as String
          : null;
      if (text != null && content is Map && content['encoding'] == 'base64') {
        try {
          text = utf8.decode(base64.decode(text));
        } on FormatException {
          text = null;
          binary++;
        }
      }
      final headers = <String, String>{};
      final list = response['headers'];
      if (list is List) {
        for (final header in list) {
          if (header is Map && header['name'] != null) {
            headers['${header['name']}'] = '${header['value'] ?? ''}';
          }
        }
      }
      final status = response['status'];
      final code = status is int ? status : int.tryParse('$status');
      if (code == null || code < 100 || code > 599) continue;
      exchanges.add(
        DevMockRecordedExchange(
          method: '${request['method'] ?? 'GET'}'.toUpperCase(),
          url: url,
          status: code,
          headers: headers,
          body: text,
          mimeType: mimeType,
        ),
      );
    }
    return devMockBatchFromExchanges(
      exchanges,
      format: 'har',
      source: file.path,
      keepIds: keepIds,
      notes: [
        if (otherHosts > 0) 'Left out $otherHosts calls to other hosts.',
        if (assets > 0) 'Left out $assets images, fonts, styles and scripts.',
        if (binary > 0) 'Left out $binary binary bodies.',
      ],
    );
  }
}
