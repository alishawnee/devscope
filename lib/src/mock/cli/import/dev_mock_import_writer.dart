import 'dart:convert';

import 'package:devscope/src/mock/cli/commands/dev_mock_init_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_templates.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_yaml_merge.dart';
import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_parser.dart';
import 'package:devscope/src/mock/core/dev_mock_privacy_check.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';
import 'package:devscope/src/mock/core/dev_mock_template.dart';
import 'package:devscope/src/redaction/debug_credential_headers.dart';
import 'package:devscope/src/redaction/debug_email_name.dart';
import 'package:devscope/src/redaction/debug_escaped_text.dart';
import 'package:devscope/src/redaction/debug_linear_scan.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

/// One real-looking value an import replaced with a fake one. The value
/// itself is never kept.
final class DevMockImportReplacement {
  /// A [kind] value replaced in [file] at [keyPath].
  const DevMockImportReplacement(this.file, this.keyPath, this.kind);

  /// The mock file, relative to the mocks folder.
  final String file;

  /// Where in the file.
  final String keyPath;

  /// What it looked like.
  final DevMockPrivacyKind kind;

  @override
  String toString() => '$file:$keyPath → ${kind.name}';
}

/// What an import wrote.
final class DevMockImportReport {
  /// Endpoint files written for the first time.
  final List<String> created = [];

  /// Endpoint files that got new (or, with --force, replaced) responses.
  final List<String> updated = [];

  /// Endpoint files the import had nothing new for.
  final List<String> unchanged = [];

  /// Body files written under bodies/.
  final List<String> bodyFiles = [];

  /// Responses added or replaced.
  int writtenResponses = 0;

  /// Responses left out because the same answer is already there.
  int duplicates = 0;

  /// Existing responses kept although the import differs (no --force).
  final List<String> kept = [];

  /// Real-looking values replaced with fakes.
  final List<DevMockImportReplacement> replacements = [];

  /// Secret headers left out (`file:keyPath`).
  final List<String> strippedHeaders = [];

  /// What the importer skipped, and other notes.
  final List<String> notes = [];

  /// Whether dev_mocks.yaml was written because the folder had none.
  bool createdManifest = false;

  /// The report as text lines.
  List<String> lines({required String dir, required String format}) {
    final endpoints = created.length + updated.length + unchanged.length;
    return [
      'Import from $format into $dir/: $endpoints endpoints, '
          '$writtenResponses responses written.',
      if (createdManifest) '  wrote $dir/dev_mocks.yaml (the folder had none)',
      for (final file in created) '  created $dir/$file',
      for (final file in updated) '  updated $dir/$file',
      for (final file in unchanged) '  same    $dir/$file',
      for (final file in bodyFiles) '  body    $dir/$file',
      for (final entry in kept)
        '  kept    $entry (differs from the import; --force to replace it)',
      if (duplicates > 0)
        'Left out $duplicates duplicate responses (already in the mocks).',
      if (replacements.isNotEmpty) ...[
        'Replaced ${replacements.length} real-looking values with fake ones '
            '(from `fake:` in dev_mocks.yaml):',
        for (final replacement in replacements) '  $replacement',
      ],
      if (strippedHeaders.isNotEmpty) ...[
        'Left out ${strippedHeaders.length} secret headers:',
        for (final header in strippedHeaders) '  $header',
      ],
      if (notes.isNotEmpty) ...['Notes:', for (final note in notes) '  $note'],
    ];
  }
}

/// Writes an imported batch into a mocks folder: merges into existing
/// endpoint files without overwriting (unless [force]), leaves out
/// duplicate responses, replaces real-looking personal data with the fake
/// values of dev_mocks.yaml, and strips secret headers.
final class DevMockImportWriter {
  /// A writer into [folder].
  DevMockImportWriter({
    required this.folder,
    required this.force,
    required this.now,
    DevMockPrivacyCheck? privacyCheck,
  }) : privacyCheck = privacyCheck ?? devMockCliPrivacyCheck();

  /// The mocks folder.
  final DevMockFolder folder;

  /// Whether imported responses replace existing ones of the same name.
  final bool force;

  /// The time written in new files' header.
  final DateTime now;

  /// Finds real-looking data.
  final DevMockPrivacyCheck privacyCheck;

  /// JSON bodies longer than this go to a file under bodies/.
  static const int maxInlineBody = 4096;

  /// Response headers never written: they describe the transfer, not the
  /// answer.
  static const Set<String> transferHeaders = {
    'content-length', 'transfer-encoding', 'connection', 'keep-alive', //
    'date', 'content-encoding', 'alt-svc', 'via', 'server', 'x-powered-by',
  };

  /// Response headers always left out as secrets (besides the redactor's
  /// secret names).
  static const Set<String> secretHeaders = {
    'set-cookie', 'cookie', 'authorization', 'proxy-authorization', //
    'x-api-key', 'x-auth-token', 'x-csrf-token', 'x-xsrf-token',
    ...DebugCredentialHeaders.tokenHeaders,
  };

  static final RegExp _emailText = RegExp(
    '$debugEmailName'
    r'@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)+',
  );
  static final RegExp _bearerText = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );

  late DevMockManifest _manifest;
  late Set<String> _allowed;
  late DevMockImportReport _report;
  late List<MapEntry<String, String>> _environment;
  var _hasConditions = false;
  Map<String, String> _files = const {};

  /// The values already compared with in each file, by what replaced them:
  /// two real numbers never become the same fake there.
  final Map<String, List<Object>> _comparedValues = {};

  /// Environment values shorter than this are not replaced (too likely to
  /// match ordinary text).
  static const int minEnvironmentValue = 6;

  /// Writes [batch]; returns what was done.
  DevMockImportReport write(DevMockImportBatch batch) {
    _report = DevMockImportReport();
    _hasConditions = batch.hasConditions;
    _readManifest();
    _environment = [
      for (final entry in batch.environment.entries)
        if (entry.value.length >= minEnvironmentValue &&
            !_allowed.contains(entry.value))
          MapEntry(
            entry.value,
            'test-${DevMockImportPaths.slug(entry.key).replaceAll('_', '-')}',
          ),
    ]..sort((a, b) => b.key.length.compareTo(a.key.length));

    _report.notes.addAll(
      batch.notes.map((note) => _cleanText(note, '', '', report: false)),
    );

    final files = _files = folder.readFiles();
    final existing = <String, _Existing>{};
    // By what a path answers: `/a/{id}` is the file's `/a/{orderId}`.
    final sameCalls = <String, _Existing>{};
    final ids = <String>{};
    // An unreadable file keeps its name: it is never written over.
    final usedFiles = {...files.keys, ...folder.unreadableFiles()};
    for (final entry in files.entries) {
      if (!entry.key.startsWith('endpoints/') ||
          !DevMockSet.dataExtensions.any(entry.key.endsWith)) {
        continue;
      }
      final endpoint = DevMockParser.endpoint(
        entry.value,
        file: entry.key,
      ).value;
      if (endpoint == null) continue;
      ids.add(endpoint.id);
      // One for all its keys: a file with several methods may be merged
      // into more than once.
      final known = _Existing(entry.key, endpoint, entry.value);
      for (final key in endpoint.keys) {
        existing.putIfAbsent(key, () => known);
      }
      if (endpoint.request.path case final path?) {
        for (final method in endpoint.request.methods) {
          sameCalls.putIfAbsent(_callsOf(method, path), () => known);
        }
      }
    }

    final groups = <String, List<DevMockImportedEndpoint>>{};
    for (final endpoint
        in batch.endpoints.map(_cleanEndpoint).map(_withReadablePath)) {
      final key = endpoint.pathPattern == null
          ? _callsOf(endpoint.method, endpoint.path)
          : endpoint.key;
      groups.putIfAbsent(key, () => []).add(endpoint);
    }
    for (final group in groups.values) {
      final first = group.first;
      final known =
          existing[first.key] ??
          (first.pathPattern == null
              ? sameCalls[_callsOf(first.method, first.path)]
              : null);
      final path = known?.endpoint.request.path ?? first.path;
      final all = [
        for (final endpoint in group)
          for (final response in endpoint.responses)
            _withParamsOf(response, from: endpoint.path, to: path),
      ];
      if (known != null) {
        _merge(known, _cleanAll(all, known.file), batch, usedFiles);
      } else {
        final (:id, :file) = _plan(first, ids, usedFiles);
        ids.add(id);
        usedFiles.add(file);
        _create(id, file, first, _cleanAll(all, file), batch, usedFiles);
      }
    }
    return _report;
  }

  /// What the router tells calls apart by: the method and the path, with
  /// every parameter alike.
  static String _callsOf(String method, String path) =>
      '$method ${DevMockRoute(methods: [method], path: path).shape}';

  /// [response] with its `when.pathParams` named as in the path [to], which
  /// answers the same calls as its own path [from].
  static DevMockImportedResponse _withParamsOf(
    DevMockImportedResponse response, {
    required String from,
    required String to,
  }) {
    final when = response.when;
    if (from == to || when == null || when.pathParams.isEmpty) return response;
    List<String> names(String path) =>
        DevMockRoute(methods: const ['GET'], path: path).paramNames;
    final renamed = Map.fromIterables(names(from), names(to));
    return DevMockImportedResponse(
      name: response.name,
      status: response.status,
      headers: response.headers,
      body: response.body,
      description: response.description,
      when: DevMockWhen(
        query: when.query,
        headers: when.headers,
        body: when.body,
        bodyText: when.bodyText,
        pathParams: [
          for (final condition in when.pathParams)
            DevMockCondition(
              renamed[condition.key] ?? condition.key,
              condition.matchers,
            ),
        ],
        state: when.state,
      ),
      setState: response.setState,
      delay: response.delay,
      fault: response.fault,
    );
  }

  void _readManifest() {
    var manifestFile = folder.manifestFile;
    if (manifestFile == null) {
      folder.write(
        DevMockSet.manifestFile,
        DevMockInitCommand.manifestTemplate,
      );
      if (!folder.fileAt('.gitignore').existsSync()) {
        folder.write('.gitignore', DevMockInitCommand.files['.gitignore']!);
      }
      _report.createdManifest = true;
      manifestFile = folder.manifestFile!;
    }
    final parsed = DevMockParser.manifest(
      manifestFile.readAsStringSync(),
      file: folder.relativePathOf(manifestFile),
    );
    _manifest = parsed.value ?? DevMockManifest();
    _allowed = {..._manifest.fake.values, ..._manifest.allow};
  }

  String _uniqueId(
    String hint,
    DevMockImportedEndpoint endpoint,
    Set<String> ids,
  ) {
    var id = hint
        .replaceAll(RegExp(r'[^A-Za-z0-9_.\-]'), '_')
        .replaceAll(RegExp(r'\.{2,}'), '.')
        .replaceAll(RegExp(r'^[.\-]+|[.\-]+$'), '');
    if (id.isEmpty || !DevMockParser.idPattern.hasMatch(id)) {
      id = DevMockImportPaths.idForRoute(
        endpoint.method,
        endpoint.pathPattern ?? endpoint.path,
      );
    }
    if (!ids.contains(id)) return id;
    for (var n = 2; ; n++) {
      if (!ids.contains('${id}_$n')) return '${id}_$n';
    }
  }

  void _create(
    String id,
    String file,
    DevMockImportedEndpoint source,
    List<DevMockResponse> responses,
    DevMockImportBatch batch,
    Set<String> usedFiles,
  ) {
    if (responses.isEmpty) return;
    final accepted = [
      for (final response in responses) _withBodyFile(response, id, usedFiles),
    ];
    final endpoint = DevMockEndpoint(
      id: id,
      file: file,
      description: source.description,
      request: DevMockRoute(
        methods: [source.method],
        path: source.pathPattern == null ? source.path : null,
        pathPattern: source.pathPattern,
      ),
      responses: accepted,
    );
    // Only an endpoint with several responses and no `when:` needs one: a
    // single response always answers.
    final needsWhen =
        accepted.length > 1 &&
        accepted.every((response) => response.when.isEmpty);
    final header = [
      '# Imported from ${batch.format}'
          '${source.source == null ? '' : ' (${source.source})'} by '
          '`mock import` on ${_date(now)}.',
      if (needsWhen) ...[
        '# TODO: add `when:` so each response answers the right request (the',
        '# first one answers until then), or force one from a scenario.',
      ],
    ].join('\n');
    folder.write(file, '$header\n${endpoint.toYaml()}');
    _report
      ..created.add(file)
      ..writtenResponses += accepted.length;
  }

  void _merge(
    _Existing known,
    List<DevMockResponse> imported,
    DevMockImportBatch batch,
    Set<String> usedFiles,
  ) {
    final endpoint = known.endpoint;
    final responses = [...endpoint.responses];
    final signatures = {for (final response in responses) _signature(response)};
    final replaced = <int>{};
    var written = 0;
    for (final response in imported) {
      if (signatures.contains(_signature(response))) {
        _report.duplicates++;
        continue;
      }
      final index = responses.indexWhere((r) => r.name == response.name);
      if (index >= 0) {
        if (!force) {
          _report.kept.add('${known.file} responses[${response.name}]');
          continue;
        }
        responses[index] = _withBodyFile(response, endpoint.id, usedFiles);
        if (index < endpoint.responses.length) replaced.add(index);
      } else {
        responses.add(_withBodyFile(response, endpoint.id, usedFiles));
      }
      written++;
    }
    if (written == 0) {
      if (!_report.unchanged.contains(known.file)) {
        _report.unchanged.add(known.file);
      }
      return;
    }
    final merged = DevMockEndpoint(
      id: endpoint.id,
      file: endpoint.file,
      description: endpoint.description,
      request: endpoint.request,
      responseOrder: endpoint.responseOrder,
      stateKey: endpoint.stateKey,
      initialState: endpoint.initialState,
      responses: responses,
    );
    final String content;
    if (known.file.endsWith('.json')) {
      content =
          '${const JsonEncoder.withIndent('  ').convert(merged.toJson())}'
          '\n';
    } else {
      content = _mergedYaml(known, merged, replaced);
    }
    folder.write(known.file, content);
    known
      ..endpoint = merged
      ..content = content;
    _report.unchanged.remove(known.file);
    if (!_report.updated.contains(known.file)) _report.updated.add(known.file);
    _report.writtenResponses += written;
    final always = responses.indexWhere((response) => response.when.isEmpty);
    if (_hasConditions &&
        endpoint.responseOrder == DevMockResponseOrder.firstMatch &&
        always >= 0 &&
        always < endpoint.responses.length &&
        responses.length > endpoint.responses.length) {
      _report.notes.add(
        '${known.file}: "${responses[always].name}" has no `when`, so the '
        'imported responses after it never answer. Move it last.',
      );
    }
  }

  /// [known]'s file holding [merged]: only the [replaced] and the new
  /// responses are written, so its comments and layout stay. A file that
  /// cannot be edited so (flow style) is written whole, with the comments at
  /// its top.
  static String _mergedYaml(
    _Existing known,
    DevMockEndpoint merged,
    Set<int> replaced,
  ) {
    final edited = devMockMergeResponsesIntoYaml(
      known.content,
      replaced: {
        for (final index in replaced) index: merged.responses[index].toJson(),
      },
      added: [
        for (final response in merged.responses.skip(
          known.endpoint.responses.length,
        ))
          response.toJson(),
      ],
    );
    if (edited != null) {
      final read = DevMockParser.endpoint(edited, file: known.file).value;
      if (read != null &&
          jsonEncode(read.toJson()) == jsonEncode(merged.toJson())) {
        return edited;
      }
    }
    final comments = known.content
        .split('\n')
        .takeWhile((line) => line.trim().isEmpty || line.startsWith('#'))
        .where((line) => line.trim().isNotEmpty);
    return [...comments, merged.toYaml()].join('\n');
  }

  /// [imported] cleaned for [file], without duplicates, with names made
  /// unique (`ok`, `ok_2`) in import order.
  List<DevMockResponse> _cleanAll(
    List<DevMockImportedResponse> imported,
    String file,
  ) {
    final cleaned = <DevMockResponse>[];
    final signatures = <String>{};
    final names = <String>{};
    for (final response in imported) {
      final clean = _clean(response, file);
      if (!signatures.add(_signature(clean))) {
        _report.duplicates++;
        continue;
      }
      cleaned.add(_renamed(clean, _uniqueName(clean.name, names)));
    }
    return cleaned;
  }

  /// The id and file of a new endpoint for [endpoint].
  ({String id, String file}) _plan(
    DevMockImportedEndpoint endpoint,
    Set<String> ids,
    Set<String> usedFiles,
  ) {
    final id = _uniqueId(endpoint.idHint, endpoint, ids);
    var file = 'endpoints/${id.replaceAll('.', '/')}.yaml';
    for (var n = 2; usedFiles.contains(file); n++) {
      file = 'endpoints/${id.replaceAll('.', '/')}_$n.yaml';
    }
    return (id: id, file: file);
  }

  String _uniqueName(String name, Set<String> names) {
    var unique = name;
    for (var n = 2; names.contains(unique); n++) {
      unique = '${name}_$n';
    }
    names.add(unique);
    return unique;
  }

  static DevMockResponse _renamed(DevMockResponse response, String name) =>
      name == response.name
      ? response
      : DevMockResponse(
          name: name,
          description: response.description,
          status: response.status,
          when: response.when,
          headers: response.headers,
          body: response.body,
          bodyFile: response.bodyFile,
          delay: response.delay,
          setState: response.setState,
          fault: response.fault,
        );

  /// [response] with a long JSON body moved to `bodies/<id>/<name>.json`.
  DevMockResponse _withBodyFile(
    DevMockResponse response,
    String id,
    Set<String> usedFiles,
  ) {
    final body = response.body;
    if (body is! Map && body is! List) return response;
    final text = const JsonEncoder.withIndent('  ').convert(body);
    if (text.length <= maxInlineBody) return response;
    final slug = DevMockImportPaths.slug(response.name);
    final stem =
        'bodies/${id.replaceAll('.', '/')}/${slug.isEmpty ? 'body' : slug}';
    var path = '$stem.json';
    for (var n = 2; usedFiles.contains(path) && !force; n++) {
      path = '${stem}_$n.json';
    }
    usedFiles.add(path);
    folder.write(path, '$text\n');
    _report.bodyFiles.add(path);
    return DevMockResponse(
      name: response.name,
      description: response.description,
      status: response.status,
      when: response.when,
      headers: response.headers,
      bodyFile: path,
      delay: response.delay,
      setState: response.setState,
      fault: response.fault,
    );
  }

  /// The JSON body of [response], read from its `bodyFile` when it has one,
  /// so a long body imported again is the same answer.
  Object? _bodyOf(DevMockResponse response) {
    final content = _files[response.bodyFile];
    if (content == null) return response.body;
    try {
      return jsonDecode(content);
    } on FormatException {
      return content;
    }
  }

  String _signature(DevMockResponse response) => jsonEncode({
    'status': response.status ?? _manifest.defaults.status,
    'headers': {
      for (final entry in response.headers.entries)
        entry.key.toLowerCase(): entry.value,
    },
    'body': _bodyOf(response),
    if (response.bodyFile case final file? when !_files.containsKey(file))
      'bodyFile': file,
    'fault': response.fault?.name,
    if (_hasConditions) ...{
      'when': response.when.toJson(),
      'delay': response.delay?.toJson(),
      'setState': {
        for (final entry in response.setState.entries)
          entry.key: entry.value.toJson(),
      },
    },
  });

  DevMockResponse _clean(DevMockImportedResponse response, String file) {
    var name = DevMockImportPaths.slug(
      _cleanText(response.name, 'responses[].name', file),
    );
    if (name.isEmpty) name = DevMockImportPaths.statusName(response.status);
    final path = 'responses[$name]';
    final headers = <String, String>{};
    for (final entry in response.headers.entries) {
      final lower = entry.key.toLowerCase();
      if (transferHeaders.contains(lower)) continue;
      if (secretHeaders.contains(lower) ||
          privacyCheck.redactor.isSecretKey(entry.key)) {
        _report.strippedHeaders.add('$file:$path.headers.${entry.key}');
        continue;
      }
      final defaultValue = _manifest.defaults.headers.entries
          .where((header) => header.key.toLowerCase() == lower)
          .map((header) => header.value)
          .firstOrNull;
      if (defaultValue != null &&
          defaultValue.toLowerCase() == entry.value.toLowerCase()) {
        continue;
      }
      final value = _cleanValue(
        entry.value,
        entry.key,
        '$path.headers.${entry.key}',
        file,
      );
      headers[entry.key] = '$value';
    }
    final description = response.description;
    return DevMockResponse(
      name: name,
      description: description == null
          ? null
          : _cleanText(description, '$path.description', file),
      status: response.fault == null ? response.status : null,
      when: _cleanWhen(response.when, '$path.when', file),
      headers: headers,
      body: _cleanValue(response.body, null, '$path.body', file),
      delay: response.delay,
      setState: {
        for (final entry in response.setState.entries)
          entry.key: switch (entry.value) {
            DevMockStateUpdate(
              op: DevMockStateOp.set,
              value: final String text,
            ) =>
              DevMockStateUpdate(
                DevMockStateOp.set,
                _cleanText(text, '$path.setState.${entry.key}', file),
              ),
            final update => update,
          },
      },
      fault: response.fault,
    );
  }

  /// [when] with secrets and real-looking data taken out: a secret header
  /// is only checked to be there, other values become the fakes the
  /// imported bodies use.
  DevMockWhen? _cleanWhen(DevMockWhen? when, String path, String file) {
    if (when == null || when.isEmpty) return null;
    DevMockMatcher present() => DevMockMatcher(DevMockMatchOp.present, true);

    DevMockMatcher check(DevMockMatcher matcher, String? key, String where) {
      switch (matcher.op) {
        case DevMockMatchOp.matches || DevMockMatchOp.notMatches:
          final text = '${matcher.expected}';
          // A fake inside an expression would match nothing useful.
          return _cleanText(text, where, file) == text ? matcher : present();
        case DevMockMatchOp.present ||
            DevMockMatchOp.absent ||
            DevMockMatchOp.lessThan ||
            DevMockMatchOp.greaterThan:
          return matcher;
        case DevMockMatchOp.oneOf when matcher.expected is List:
          return DevMockMatcher(matcher.op, [
            for (final option in matcher.expected! as List<Object?>)
              _cleanCompared(option, key, where, file),
          ]);
        case DevMockMatchOp.equals ||
            DevMockMatchOp.notEquals ||
            DevMockMatchOp.contains ||
            DevMockMatchOp.oneOf:
          return DevMockMatcher(
            matcher.op,
            _cleanCompared(matcher.expected, key, where, file),
          );
      }
    }

    // Two checks may have become the same `present: true`.
    List<DevMockMatcher> once(Iterable<DevMockMatcher> matchers) =>
        {for (final matcher in matchers) matcher.op: matcher}.values.toList();

    List<DevMockCondition> clean(
      List<DevMockCondition> conditions,
      String section, {
      bool isHeader = false,
    }) {
      final cleaned = <DevMockCondition>[];
      for (final condition in conditions) {
        final key = condition.key;
        final where = '$path.$section.$key';
        // A key that holds personal data cannot be matched on: left out.
        if (_cleanText(key, '$path.$section.<key>', file) != key) continue;
        final isSecret =
            isHeader &&
            (secretHeaders.contains(key.toLowerCase()) ||
                privacyCheck.redactor.isSecretKey(key));
        if (isSecret &&
            condition.matchers.any(
              (matcher) =>
                  matcher.op != DevMockMatchOp.present &&
                  matcher.op != DevMockMatchOp.absent,
            )) {
          _report.strippedHeaders.add('$file:$where (only its presence)');
          cleaned.add(DevMockCondition(key, [present()]));
          continue;
        }
        cleaned.add(
          DevMockCondition(
            key,
            once([
              for (final matcher in condition.matchers)
                check(matcher, key.split('.').last, where),
            ]),
          ),
        );
      }
      return cleaned;
    }

    return DevMockWhen(
      query: clean(when.query, 'query'),
      headers: clean(when.headers, 'headers', isHeader: true),
      body: clean(when.body, 'body'),
      bodyText: once([
        for (final matcher in when.bodyText)
          check(matcher, null, '$path.bodyText'),
      ]),
      pathParams: clean(when.pathParams, 'pathParams'),
      state: [
        for (final condition in when.state)
          DevMockCondition(condition.key, [
            for (final matcher in condition.matchers)
              switch (matcher.expected) {
                final String text => DevMockMatcher(
                  matcher.op,
                  _cleanText(text, '$path.state.${condition.key}', file),
                ),
                _ => matcher,
              },
          ]),
      ],
    );
  }

  /// [endpoint] with real-looking data and environment values taken out
  /// of its path (ids kept by --keep-ids, Bruno and Postman variables),
  /// description and source.
  DevMockImportedEndpoint _cleanEndpoint(DevMockImportedEndpoint endpoint) {
    final where = 'endpoint ${endpoint.method}';
    var count = 0;
    final segments = [
      for (final segment in endpoint.path.split('/'))
        if (segment.isEmpty || segment.startsWith('{'))
          segment
        else if (_isPrivate(segment, '$where request.path', where))
          '{value${++count == 1 ? '' : count}}'
        else
          segment,
    ];
    final path = segments.join('/');
    // A real-looking part of a pattern becomes "any segment".
    final pattern = endpoint.pathPattern
        ?.split('/')
        .map(
          (part) =>
              part.isNotEmpty &&
                  _isPrivate(part, '$where request.pathPattern', where)
              ? '[^/]+'
              : part,
        )
        .join('/');
    final changed = path != endpoint.path || pattern != endpoint.pathPattern;
    final target = pattern ?? path;
    final description = endpoint.description;
    final source = endpoint.source;
    final isRouteId =
        endpoint.idHint ==
        DevMockImportPaths.idForRoute(
          endpoint.method,
          endpoint.pathPattern ?? endpoint.path,
        );
    return DevMockImportedEndpoint(
      method: endpoint.method,
      path: path,
      pathPattern: pattern,
      idHint: changed && isRouteId || _isPrivateId(endpoint.idHint, where)
          ? DevMockImportPaths.idForRoute(endpoint.method, target)
          : endpoint.idHint,
      responses: endpoint.responses,
      description: description == null
          ? null
          : _cleanText(description, 'description', where),
      source: source == null
          ? null
          : changed
          ? '${endpoint.method} $target'
          : _cleanText(source, 'source', where, report: false),
    );
  }

  /// Whether an id made from a request's name holds real-looking data.
  bool _isPrivateId(String id, String where) {
    final findings = privacyCheck.scanText(
      // A blank in the name is `_` in its id.
      id.replaceAll('_', ' '),
      allowed: _allowed,
    );
    if (findings.isEmpty) return false;
    _report.replacements.add(
      DevMockImportReplacement(where, 'id', findings.first.kind),
    );
    return true;
  }

  static final RegExp _wholeParam = RegExp(r'^\{([^{}]+)\}$');

  /// [endpoint] with a path the mock format can hold: blanks escaped, a
  /// parameter named twice numbered, and a parameter that is only a part
  /// of a segment (`{name}.json`) written as a `pathPattern`.
  static DevMockImportedEndpoint _withReadablePath(
    DevMockImportedEndpoint endpoint,
  ) {
    if (endpoint.pathPattern != null) return endpoint;
    final names = <String>{};
    String unique(String name) {
      var result = name;
      for (var n = 2; !names.add(result); n++) {
        result = '$name$n';
      }
      return result;
    }

    final segments = endpoint.path
        .replaceAllMapped(
          RegExp(r'\s'),
          (match) => Uri.encodeComponent(match[0]!),
        )
        .split('/');
    final isPlain = segments.every(
      (segment) =>
          !segment.contains(RegExp('[{}]')) || _wholeParam.hasMatch(segment),
    );
    final path = isPlain
        ? [
            for (final segment in segments)
              if (_wholeParam.firstMatch(segment)?[1] case final name?)
                '{${unique(name)}}'
              else
                segment,
          ].join('/')
        : '';
    final pattern = isPlain
        ? null
        : segments
              .map(
                (segment) => segment.replaceAllMapped(
                  RegExp(r'\{([^{}]+)\}|[^{}]+|[{}]'),
                  (match) => switch (match[1]) {
                    final String name =>
                      '(?<${unique(DevMockImportPaths.paramName(name))}>[^/]+)',
                    null => DevMockWireMockTemplates.quoteRegex(match[0]!),
                  },
                ),
              )
              .join('/');
    if (path == endpoint.path) return endpoint;
    return DevMockImportedEndpoint(
      method: endpoint.method,
      path: path,
      pathPattern: pattern,
      idHint: endpoint.idHint,
      responses: endpoint.responses,
      description: endpoint.description,
      source: endpoint.source,
    );
  }

  /// Whether [segment] (of a path) holds an environment value or looks
  /// real; reported as [path] of [file].
  bool _isPrivate(String segment, String path, String file) {
    if (_withoutEnvironment(segment, path, file) != segment) return true;
    final findings = privacyCheck.scanText(
      segment,
      keyPath: path,
      allowed: _allowed,
    );
    if (findings.isEmpty) return false;
    _report.replacements.add(
      DevMockImportReplacement(file, path, findings.first.kind),
    );
    return true;
  }

  /// Free text (a description, a map key) with environment values and
  /// real-looking data replaced; never made a template.
  String _cleanText(
    String text,
    String path,
    String file, {
    bool report = true,
  }) {
    final cleaned = _withoutEnvironment(text, path, file, report: report);
    final findings = privacyCheck.scanText(
      cleaned,
      keyPath: path,
      allowed: _allowed,
    );
    if (findings.isEmpty) return cleaned;
    if (report) {
      _report.replacements.add(
        DevMockImportReplacement(file, path, findings.first.kind),
      );
    }
    final scrubbed = _scrub(cleaned);
    if (privacyCheck
        .scanText(scrubbed, keyPath: path, allowed: _allowed)
        .isEmpty) {
      return scrubbed;
    }
    return '(removed by mock import: it looked like personal data)';
  }

  /// [text] with every environment value replaced by `test-<name>`.
  String _withoutEnvironment(
    String text,
    String path,
    String file, {
    bool report = true,
  }) {
    var cleaned = text;
    for (final entry in _environment) {
      if (!cleaned.contains(entry.key)) continue;
      cleaned = cleaned.replaceAll(entry.key, entry.value);
      if (report) {
        _report.replacements.add(
          DevMockImportReplacement(file, path, DevMockPrivacyKind.secretValue),
        );
      }
    }
    return cleaned;
  }

  /// [value], which a `when` compares with, cleaned: the second real value
  /// of [file] that would get a fake already used becomes `test-value-2`,
  /// so each response still answers its own request.
  Object? _cleanCompared(Object? value, String? key, String path, String file) {
    final cleaned = _cleanValue(value, key, path, file, isTemplate: false);
    if (value is! String && value is! num || cleaned == value) return cleaned;
    final originals = _comparedValues.putIfAbsent('$file $cleaned', () => []);
    var index = originals.indexOf(value!);
    if (index < 0) {
      index = originals.length;
      originals.add(value);
    }
    return index == 0 ? cleaned : 'test-value-${index + 1}';
  }

  /// [value] with real-looking data replaced and, when [isTemplate] (what
  /// a response sends), every `{{` escaped.
  Object? _cleanValue(
    Object? value,
    String? key,
    String path,
    String file, {
    bool isTemplate = true,
  }) {
    switch (value) {
      case final Map<Object?, Object?> map:
        final cleaned = <String, Object?>{};
        for (final entry in map.entries) {
          final base = _cleanText('${entry.key}', '$path.<key>', file);
          var name = base;
          for (var n = 2; cleaned.containsKey(name); n++) {
            name = '${base}_$n';
          }
          cleaned[name] = _cleanValue(
            entry.value,
            name,
            '$path.$name',
            file,
            isTemplate: isTemplate,
          );
        }
        return cleaned;
      case final List<Object?> list:
        return [
          for (final (index, item) in list.indexed)
            _cleanValue(
              item,
              key,
              '$path[$index]',
              file,
              isTemplate: isTemplate,
            ),
        ];
      case final String text:
        final cleaned =
            _private(_withoutEnvironment(text, path, file), key, path, file)
                as String;
        return isTemplate ? escapeTemplates(cleaned) : cleaned;
      case final num number:
        return _private(number, key, path, file);
      default:
        return value;
    }
  }

  List<DevMockPrivacyFinding> _findings(
    Object value,
    String? key,
    String path,
  ) {
    if (key == null) {
      return privacyCheck.scanText('$value', keyPath: path, allowed: _allowed);
    }
    return privacyCheck.scanValue(
      {key: value},
      keyPath: path,
      allowed: _allowed,
      parentPath: true,
    );
  }

  /// [value], or a fake in its place when it looks real.
  Object _private(Object value, String? key, String path, String file) {
    final findings = _findings(value, key, path);
    if (findings.isEmpty) return value;
    final kind = findings.first.kind;
    _report.replacements.add(DevMockImportReplacement(file, path, kind));
    if (value is String) {
      final scrubbed = _scrub(value);
      if (scrubbed != value && _findings(scrubbed, key, path).isEmpty) {
        return scrubbed;
      }
    }
    return _fakeFor(kind, key, value);
  }

  /// [text] with emails, phones, tokens and the real-looking values of its
  /// fields (XML, a form) replaced, in what is escaped in it too.
  String _scrub(String text, [int encodings = 0]) {
    var scrubbed = _scrubWritten(text);
    final plain = debugWithoutHidingEscapes(scrubbed);
    if (plain != scrubbed) {
      final scrubbedPlain = _scrubWritten(plain);
      if (scrubbedPlain != plain) scrubbed = scrubbedPlain;
    }
    // As far as the privacy check looks.
    if (encodings == 3 || !scrubbed.contains('%')) return scrubbed;
    return debugMaskEncodedValues(
      scrubbed,
      (decoded) => _scrub(decoded, encodings + 1),
    );
  }

  String _scrubWritten(String text) {
    final token = _fake(const ['token']) ?? 'test-token';
    var scrubbed = debugReplaceJwts(text, token)
        .replaceAll(_bearerText, 'Bearer $token')
        .replaceAll(_emailText, _fake(const ['email']) ?? 'user@example.com');
    for (final pattern in [
      ...privacyCheck.extraPhonePatterns,
      SensitiveDataRedactor.internationalPhonePattern,
    ]) {
      scrubbed = scrubbed.replaceAll(
        pattern,
        _fake(const ['phone', 'mobile']) ?? 'test-phone',
      );
    }
    return privacyCheck.replaceFields(
      scrubbed,
      (kind, key, value) => '${_fakeFor(kind, key, value)}',
      allowed: _allowed,
    );
  }

  String? _fake(List<String> names) {
    for (final name in names) {
      for (final entry in _manifest.fake.entries) {
        if (entry.key.toLowerCase() == name.toLowerCase()) return entry.value;
      }
    }
    return null;
  }

  Object _fakeFor(DevMockPrivacyKind kind, String? key, Object original) {
    final field = key ?? '';
    return switch (kind) {
      DevMockPrivacyKind.phone =>
        _fake([field, 'phone', 'mobile']) ?? 'test-phone',
      DevMockPrivacyKind.email => _fake([field, 'email']) ?? 'user@example.com',
      DevMockPrivacyKind.token =>
        '$original'.trimLeft().toLowerCase().startsWith('bearer')
            ? 'Bearer ${_fake(const ['token']) ?? 'test-token'}'
            : _fake([field, 'token']) ?? 'test-token',
      DevMockPrivacyKind.cardOrIban =>
        _fake([field, 'card', 'iban']) ?? 'test-card-0000',
      DevMockPrivacyKind.personalField =>
        original is num ? 10000000 : _fake([field, 'id']) ?? '0000000000',
      DevMockPrivacyKind.secretValue =>
        _fake([field, 'token', 'secret']) ?? 'test-secret',
    };
  }

  /// [text] with every `{{` escaped (`\{{`): imported data is never a
  /// live template, even when it happens to be a valid one (a Postman
  /// `{{$guid}}`, a Bruno variable, or a recorded
  /// `{{request.headers.authorization}}`). Importers write no templates
  /// of their own.
  static String escapeTemplates(String text) =>
      DevMockTemplate.hasTags(text) ? text.replaceAll('{{', r'\{{') : text;

  static String _date(DateTime time) {
    final utc = time.toUtc();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)}';
  }
}

final class _Existing {
  _Existing(this.file, this.endpoint, this.content);

  final String file;
  DevMockEndpoint endpoint;
  String content;
}
