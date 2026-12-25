import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_exporter.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_templates.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_wiremock_patterns.dart';
import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_import_paths.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';

/// Reads WireMock stub mappings: a WireMock folder (`mappings/` and
/// `__files/`), a mappings folder, one mapping file, or the JSON of
/// `GET /__admin/mappings`.
///
/// Stubs with the same method and URL become one endpoint, in the order
/// WireMock tries them (priority, then the newest). Request patterns become
/// `when`, scenarios become state, and delays and faults are kept. A
/// pattern with no `when` form is left out and listed in the notes.
final class DevMockWireMockImporter {
  /// An importer of the file or folder at [path].
  const DevMockWireMockImporter(this.path);

  /// The file or folder.
  final String path;

  /// WireMock's priority of a stub that names none.
  static const int defaultPriority = 5;

  /// Reads the stubs.
  DevMockImportBatch read() => _Reader(path).read();
}

final class _Stub {
  _Stub(String label, this.json, this.order) : label = _withoutNumbers(label);

  /// Where it was read (file, and number in it), for notes.
  final String label;
  final Map<Object?, Object?> json;

  /// Its turn among stubs of the same priority: lower answers first.
  final int order;

  int get priority => switch (json['priority']) {
    final int value => value,
    _ => DevMockWireMockImporter.defaultPriority,
  };
}

final class _Route {
  const _Route({
    this.path,
    this.pattern,
    this.query = const {},
    this.paramNames = const {},
  });

  final String? path;
  final String? pattern;

  /// The query parameters of a `url`.
  final DevMockConditionMap query;

  /// The stub's names of the path parameters, to the ones in [path].
  final Map<String, String> paramNames;

  String get target => pattern ?? path!;
}

/// WireMock names recorded files and stubs after their URL, which may hold
/// a phone or account number: [text] with long numbers taken out.
String _withoutNumbers(String text) => text.replaceAll(RegExp(r'\d{6,}'), 'n');

typedef _Read = ({DevMockImportedResponse response, bool isLoose, int turn});

/// The answers of one method and URL, in the order WireMock tries them.
final class _Answers {
  _Answers(this.method, this.route, this.label);

  final String method;
  final _Route route;
  final String label;
  final List<_Read> all = [];
}

final class _Reader {
  _Reader(this.path);

  final String path;
  final List<String> notes = [];
  final List<Directory> bodyFolders = [];
  final Map<String, String> _pathsByShape = {};
  final Map<String, String> _stateKeys = {};
  var templated = 0;
  var _turn = 0;
  var hasStates = false;
  var ignoresExtra = false;
  var ordersArrays = false;

  DevMockImportBatch read() {
    final stubs = _stubs()
      ..sort((a, b) {
        final byPriority = a.priority.compareTo(b.priority);
        return byPriority != 0 ? byPriority : a.order.compareTo(b.order);
      });
    final routes = <String, _Answers>{};
    for (final stub in stubs) {
      final request = stub.json['request'];
      final response = stub.json['response'];
      if (request is! Map || response is! Map) {
        notes.add(
          '${stub.label}: left out, not a stub with a request and a '
          'response.',
        );
        continue;
      }
      if (response['proxyBaseUrl'] != null) {
        notes.add(
          '${stub.label}: left out, it is a proxy. Use `unmatched:` '
          'in dev_mocks.yaml.',
        );
        continue;
      }
      final route = _route(request, stub.label);
      if (route == null) continue;
      final method = '${request['method'] ?? 'ANY'}'.toUpperCase();
      routes
          .putIfAbsent(
            '$method ${route.target}',
            () => _Answers(method, route, stub.label),
          )
          .all
          .add(_response(stub, request, response, route));
    }

    final endpoints = [
      for (final answers in _withoutSharedAny(routes.values.toList()))
        DevMockImportedEndpoint(
          method: answers.method,
          path: answers.route.path ?? '',
          pathPattern: answers.route.pattern,
          idHint: DevMockImportPaths.idForRoute(
            answers.method,
            answers.route.target,
          ),
          // Last, so that a missing condition never hides an exact stub.
          responses: [
            for (final answer in answers.all)
              if (!answer.isLoose) answer.response,
            for (final answer in answers.all)
              if (answer.isLoose) answer.response,
          ],
          source: answers.label,
        ),
    ];
    if (templated > 0) {
      notes.add(
        '$templated responses hold `{{…}}` (WireMock templates); written as '
        'text. Rewrite them as mock templates and remove the `\\`.',
      );
    }
    if (hasStates) {
      notes.add(
        'WireMock scenarios became state keys: the state '
        '"${DevMockWireMockExporter.started}" is 0.',
      );
    }
    if (ignoresExtra) {
      notes.add(
        '`equalToJson` became one check per field: a body with more fields '
        'matches too.',
      );
    }
    if (ordersArrays) {
      notes.add('`ignoreArrayOrder` is left out: lists are compared in order.');
    }
    return DevMockImportBatch(
      format: 'wiremock',
      source: path,
      endpoints: endpoints,
      notes: notes,
      hasConditions: true,
    );
  }

  /// The methods an `ANY` stub is written for beside a stub of one method.
  static const List<String> _anyMethods = [
    'GET', 'POST', 'PUT', 'PATCH', 'DELETE', //
  ];

  /// [routes] where no URL has both an `ANY` endpoint and one of a single
  /// method: the mocks would try them in file order, not by priority. The
  /// answers for any method join each method's.
  static List<_Answers> _withoutSharedAny(List<_Answers> routes) {
    final byTarget = <String, List<_Answers>>{};
    for (final route in routes) {
      byTarget.putIfAbsent(route.route.target, () => []).add(route);
    }
    final result = <_Answers>[];
    for (final group in byTarget.values) {
      final any = group.where((route) => route.method == 'ANY').firstOrNull;
      if (any == null || group.length == 1) {
        result.addAll(group);
        continue;
      }
      final single = {
        for (final route in group)
          if (route != any) route.method: route,
      };
      for (final method in {...single.keys, ..._anyMethods}) {
        final own = single[method];
        final merged = _Answers(method, any.route, own?.label ?? any.label);
        merged.all
          ..addAll([...?own?.all, ...any.all])
          ..sort((a, b) => a.turn.compareTo(b.turn));
        result.add(merged);
      }
    }
    return result;
  }

  // ---- Files -------------------------------------------------------------

  List<_Stub> _stubs() {
    final List<File> files;
    final Directory base;
    if (FileSystemEntity.isDirectorySync(path)) {
      final folder = Directory(path);
      if ([folder, folder.absolute.parent].any(
        (each) => File(
          '${each.path}/${DevMockWireMockExporter.exportFile}',
        ).existsSync(),
      )) {
        throw DevMockImportException(
          '$path was written by `mock export wiremock`. Import nothing from '
          'it: change the mocks it was exported from.',
        );
      }
      final mappings = Directory('$path/mappings');
      final isRoot = mappings.existsSync();
      base = isRoot ? mappings : folder;
      bodyFolders.addAll([
        Directory('$path/__files'),
        if (!isRoot) Directory('${folder.absolute.parent.path}/__files'),
      ]);
      files = [
        for (final entity in base.listSync(recursive: true))
          if (entity is File &&
              entity.path.endsWith('.json') &&
              !devMockRelativePath(
                base.path,
                entity.path,
              ).startsWith('__files/'))
            entity,
      ]..sort((a, b) => a.path.compareTo(b.path));
      if (files.isEmpty) {
        throw DevMockImportException(
          'No stub mappings (*.json) in ${base.path}.',
        );
      }
    } else {
      final file = File(path);
      if (!file.existsSync()) {
        throw DevMockImportException('No WireMock file or folder at $path.');
      }
      base = file.absolute.parent;
      bodyFolders.addAll([
        Directory('${base.path}/__files'),
        Directory('${base.parent.path}/__files'),
      ]);
      files = [file];
    }

    final stubs = <_Stub>[];
    for (final file in files) {
      final name = devMockRelativePath(base.path, file.absolute.path);
      final json = _json(file);
      if (json is! Map) {
        notes.add('$name: left out, not a stub mapping.');
        continue;
      }
      final list = json['mappings'];
      if (list is! List) {
        stubs.add(_Stub(name, json, -stubs.length));
        continue;
      }
      final items = [
        for (final (index, item) in list.indexed)
          if (item is Map) ('$name #${index + 1}', item),
      ];
      // WireMock adds a file's stubs in order and the newest answers
      // first. The admin API lists the newest first already.
      for (final (label, item)
          in json['meta'] is Map ? items.reversed : items) {
        stubs.add(_Stub(label, item, -stubs.length));
      }
    }
    return stubs;
  }

  static Object? _json(File file) {
    try {
      return jsonDecode(file.readAsStringSync());
    } on FormatException catch (error) {
      throw DevMockImportException(
        '${file.path} is not valid JSON: ${error.message}.',
      );
    } on FileSystemException catch (error) {
      throw DevMockImportException(
        '${file.path} cannot be read: ${error.message}.',
      );
    }
  }

  // ---- Request -----------------------------------------------------------

  _Route? _route(Map<Object?, Object?> request, String label) {
    if (request['url'] case final String url) {
      final query = <String, List<DevMockMatcher>>{};
      final cut = url.indexOf('?');
      if (cut >= 0) {
        try {
          final all = Uri(query: url.substring(cut + 1)).queryParametersAll;
          for (final MapEntry(:key, :value) in all.entries) {
            query[key] = [
              DevMockMatcher(
                DevMockMatchOp.equals,
                value.length == 1 ? value.single : value,
              ),
            ];
          }
        } catch (_) {
          // A FormatException or an ArgumentError, by what is wrong.
          notes.add('$label: the query of its url cannot be read; left out.');
        }
      }
      return _pathRoute(url, query: query);
    }
    final exact = request['urlPath'] ?? request['urlPathTemplate'];
    if (exact is String) {
      return _pathRoute(exact);
    }
    var pattern = request['urlPathPattern'];
    if (pattern is! String) {
      pattern = request['urlPattern'];
      if (pattern is String) {
        // The query part of a urlPattern: `(\?.*)?` or `\?a=.*`.
        final optional = RegExp(r'\((?:\?:)?\\\?.*\)\??$').firstMatch(pattern);
        final cut = optional?.start ?? pattern.indexOf(r'\?');
        if (cut >= 0) {
          if (optional == null) {
            notes.add(
              '$label: the query in its urlPattern is not checked; add '
              '`when: {query: …}`.',
            );
          }
          pattern = pattern.substring(0, cut);
        }
      }
    }
    if (pattern is! String ||
        const {'.*', '/.*', '.+', '/.+'}.contains(pattern)) {
      notes.add(
        '$label: left out, it answers every path and would hide the real '
        'API. Use `unmatched:` in dev_mocks.yaml.',
      );
      return null;
    }
    if (RegExp(r'^/[A-Za-z0-9_\-/]*$').hasMatch(pattern)) {
      return _pathRoute(pattern);
    }
    final regex = DevMockWireMockPatterns.regExp(pattern);
    if (regex == null) {
      notes.add(
        '$label: left out, its URL pattern is a Java regular expression '
        'Dart cannot read.',
      );
      return null;
    }
    return _Route(pattern: regex);
  }

  static final RegExp _param = RegExp(r'\{([^{}/]+)\}');

  /// The route of [url]. Stubs whose paths differ only in parameter names
  /// (`/a/{id}`, `/a/{key}`) share the first one's path, so their priority
  /// holds.
  _Route _pathRoute(String url, {DevMockConditionMap query = const {}}) {
    final path = DevMockImportPaths.pathOf(url);
    if (path.contains('%')) {
      // The mocks compare decoded paths, but a pattern also with the path
      // as sent.
      return _Route(
        pattern: path.replaceAllMapped(
          RegExp(r'\{[^{}/]+\}|[^{}]+'),
          (match) => match[0]!.startsWith('{')
              ? '(?<${match[0]!.substring(1, match[0]!.length - 1)}>[^/]+)'
              : DevMockWireMockTemplates.quoteRegex(match[0]!),
        ),
        query: query,
      );
    }
    final shared = _pathsByShape.putIfAbsent(
      path.replaceAll(_param, '{}'),
      () => path,
    );
    final names = _param.allMatches(shared).map((match) => match[1]!);
    return _Route(
      path: shared,
      query: query,
      paramNames: Map.fromIterables(
        _param.allMatches(path).map((match) => match[1]!),
        names,
      ),
    );
  }

  static const Set<String> _readRequestKeys = {
    'method', 'url', 'urlPath', 'urlPathTemplate', 'urlPathPattern', //
    'urlPattern', 'queryParameters', 'headers', 'pathParameters',
    'bodyPatterns', 'formParameters', 'basicAuthCredentials',
  };

  ({DevMockWhen when, List<String> left}) _when(
    _Stub stub,
    Map<Object?, Object?> request,
    _Route route,
  ) {
    final left = <String>[
      for (final key in request.keys)
        if (!_readRequestKeys.contains(key)) '$key',
    ];

    void add(
      DevMockConditionMap into,
      DevMockConditionMap? conditions,
      String what,
    ) {
      if (conditions == null) {
        left.add(what);
        return;
      }
      for (final MapEntry(:key, :value) in conditions.entries) {
        if (!DevMockWireMockPatterns.merge(
          into.putIfAbsent(key, () => []),
          value,
        )) {
          left.add('$what ($key)');
        }
      }
    }

    void section(
      String name,
      DevMockConditionMap into, {
      String? Function(String key)? keyOf,
    }) {
      final patterns = request[name];
      if (patterns is! Map) return;
      for (final entry in patterns.entries) {
        final pattern = entry.value;
        final key = keyOf == null ? '${entry.key}' : keyOf('${entry.key}');
        final checks = pattern is Map
            ? DevMockWireMockPatterns.matchers(pattern)
            : null;
        add(
          into,
          key == null || checks == null ? null : {key: checks},
          '$name.${entry.key}',
        );
      }
    }

    final query = {...route.query};
    final headers = <String, List<DevMockMatcher>>{};
    final pathParams = <String, List<DevMockMatcher>>{};
    final body = <String, List<DevMockMatcher>>{};
    final text = <DevMockMatcher>[];
    section('queryParameters', query);
    section('headers', headers);
    section(
      'pathParameters',
      pathParams,
      keyOf: (key) => route.paramNames[DevMockImportPaths.paramName(key)],
    );
    section('formParameters', body, keyOf: DevMockWireMockPatterns.topKey);
    if (request['basicAuthCredentials'] != null) {
      // The credentials themselves are never copied.
      headers['Authorization'] = [DevMockMatcher(DevMockMatchOp.present, true)];
      left.add('basicAuthCredentials (only that the header is there)');
    }

    final patterns = request['bodyPatterns'];
    for (final pattern in patterns is List ? patterns : const <Object?>[]) {
      if (pattern is! Map) continue;
      if (pattern.containsKey('equalToJson')) {
        if (pattern['ignoreExtraElements'] != true) ignoresExtra = true;
        if (pattern['ignoreArrayOrder'] == true) ordersArrays = true;
        add(
          body,
          DevMockWireMockPatterns.jsonConditions(pattern['equalToJson']),
          'bodyPatterns.equalToJson',
        );
      } else if (pattern.containsKey('matchesJsonPath')) {
        add(
          body,
          DevMockWireMockPatterns.jsonPathConditions(
            pattern['matchesJsonPath'],
          ),
          'bodyPatterns.matchesJsonPath',
        );
      } else {
        final checks = DevMockWireMockPatterns.matchers(pattern, isText: true);
        if (checks == null || !DevMockWireMockPatterns.merge(text, checks)) {
          left.add('bodyPatterns.${pattern.keys.join('+')}');
        }
      }
    }

    final state = <DevMockCondition>[];
    final scenario = stub.json['scenarioName'];
    final required = stub.json['requiredScenarioState'];
    if (scenario != null && required != null) {
      hasStates = true;
      state.add(
        DevMockCondition(_stateKey(scenario), [
          DevMockMatcher(
            DevMockMatchOp.equals,
            required == DevMockWireMockExporter.started ? 0 : '$required',
          ),
        ]),
      );
    }

    List<DevMockCondition> conditions(DevMockConditionMap map) => [
      for (final entry in map.entries)
        if (entry.value.isNotEmpty) DevMockCondition(entry.key, entry.value),
    ];
    return (
      when: DevMockWhen(
        query: conditions(query),
        headers: conditions(headers),
        pathParams: conditions(pathParams),
        body: conditions(body),
        bodyText: text,
        state: state,
      ),
      left: left,
    );
  }

  /// The state key of [scenario]: its name in letters and digits, made
  /// unique (`scenario`, `scenario_2` for names in other scripts).
  String _stateKey(Object? scenario) => _stateKeys.putIfAbsent('$scenario', () {
    final slug = DevMockImportPaths.slug('$scenario');
    final base = DevMockImportPaths.paramName(slug.isEmpty ? 'scenario' : slug);
    var key = base;
    for (var n = 2; _stateKeys.containsValue(key); n++) {
      key = '${base}_$n';
    }
    return key;
  });

  // ---- Response ----------------------------------------------------------

  _Read _response(
    _Stub stub,
    Map<Object?, Object?> request,
    Map<Object?, Object?> response,
    _Route route,
  ) {
    final (when: conditions, :left) = _when(stub, request, route);
    final label = stub.label;
    if (left.isNotEmpty) {
      notes.add(
        '$label: no `when` form for ${left.join(', ')}; the response is '
        'less strict than the stub, so it comes last in its file.',
      );
    }
    for (final key in const ['postServeActions', 'serveEventListeners']) {
      final value = stub.json[key];
      if ((value is List && value.isNotEmpty) ||
          (value is Map && value.isNotEmpty)) {
        notes.add('$label: $key (webhooks) left out.');
      }
    }

    final setState = <String, DevMockStateUpdate>{};
    final next = stub.json['newScenarioState'];
    if (stub.json['scenarioName'] != null && next != null) {
      hasStates = true;
      setState[_stateKey(
        stub.json['scenarioName'],
      )] = next == DevMockWireMockExporter.started
          ? const DevMockStateUpdate(DevMockStateOp.reset)
          : DevMockStateUpdate(DevMockStateOp.set, '$next');
    }

    final fault = response['fault'];
    if (fault != null && fault != 'CONNECTION_RESET_BY_PEER') {
      notes.add('$label: the fault $fault became connectionReset.');
    }
    final headers = <String, String>{};
    if (response['headers'] case final Map<Object?, Object?> map) {
      for (final MapEntry(:key, :value) in map.entries) {
        headers['$key'] = value is List ? value.join(', ') : '$value';
      }
    }
    final body = fault == null ? _body(response, label) : null;
    if (fault == null &&
        (_hasTemplate(body) || headers.values.any(_hasTemplate))) {
      templated++;
    }
    final status = switch (response['status']) {
      final int value when value >= 100 && value <= 599 => value,
      _ => 200,
    };
    return (
      response: DevMockImportedResponse(
        name: _withoutNumbers(
          '${stub.json['name'] ?? DevMockImportPaths.statusName(status)}',
        ),
        status: status,
        headers: fault == null ? headers : const {},
        body: body,
        when: conditions,
        setState: setState,
        delay: _delay(response, label),
        fault: fault == null ? null : DevMockFault.connectionReset,
      ),
      isLoose: left.isNotEmpty,
      turn: _turn++,
    );
  }

  Object? _body(Map<Object?, Object?> response, String label) {
    final json = response['jsonBody'];
    if (json != null) return json is String ? jsonEncode(json) : json;
    final text = response['body'];
    if (text is String) return _decode(text);
    final List<int> bytes;
    if (response['base64Body'] case final String encoded) {
      try {
        bytes = base64Decode(encoded);
      } on FormatException {
        notes.add('$label: its base64Body cannot be read; left out.');
        return null;
      }
    } else if (response['bodyFileName'] case final String name) {
      final safe = devMockSafeRelativePath(
        name.startsWith('/') ? name.substring(1) : name,
      );
      final file = safe == null
          ? null
          : bodyFolders
                .map((folder) => File('${folder.path}/$safe'))
                .where((file) => file.existsSync())
                .firstOrNull;
      if (file == null) {
        notes.add('$label: its bodyFileName is not in __files; left out.');
        return null;
      }
      bytes = file.readAsBytesSync();
    } else {
      return null;
    }
    try {
      return _decode(utf8.decode(bytes));
    } on FormatException {
      notes.add('$label: its body is binary; left out.');
      return null;
    }
  }

  static Object? _decode(String text) {
    if (text.isEmpty) return null;
    final trimmed = text.trim();
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) return text;
    try {
      return jsonDecode(trimmed);
    } on FormatException {
      return text;
    }
  }

  static bool _hasTemplate(Object? value) => switch (value) {
    final String text => text.contains('{{'),
    final Map<Object?, Object?> map => map.values.any(_hasTemplate),
    final List<Object?> list => list.any(_hasTemplate),
    _ => false,
  };

  DevMockDelay? _delay(Map<Object?, Object?> response, String label) {
    Duration millis(Object? value) =>
        Duration(milliseconds: value is num && value > 0 ? value.round() : 0);

    DevMockDelay? fixed(Object? value) {
      final duration = millis(value);
      return duration == Duration.zero ? null : DevMockDelay.fixed(duration);
    }

    final distribution = response['delayDistribution'];
    if (distribution is Map) {
      switch (distribution['type']) {
        case 'uniform':
          final lower = millis(distribution['lower']);
          final upper = millis(distribution['upper']);
          return upper < lower ? null : DevMockDelay.range(lower, upper);
        case 'fixed':
          return fixed(distribution['milliseconds']);
        case 'lognormal':
          notes.add('$label: its lognormal delay became its median.');
          return fixed(distribution['median']);
        default:
          notes.add('$label: its delayDistribution is left out.');
      }
    }
    final dribble = response['chunkedDribbleDelay'];
    if (dribble is Map) {
      notes.add('$label: chunkedDribbleDelay became one delay.');
      return fixed(dribble['totalDuration']);
    }
    return fixed(response['fixedDelayMilliseconds']);
  }
}
