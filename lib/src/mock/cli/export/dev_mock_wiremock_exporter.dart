import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_host.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_exporter.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_templates.dart';
import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';

/// `mock export wiremock`: WireMock 3 stub mappings, body files, a
/// docker-compose.yml and a README, for a mock server in Docker.
///
/// - Each response is a stub; `when` becomes request patterns
///   (`queryParameters`, `headers`, `pathParameters`, `bodyPatterns` with
///   `matchesJsonPath`), and response order becomes stub priority.
/// - Templates become WireMock response templates (stubs carry the
///   `response-template` transformer; WireMock runs with
///   `--local-response-templating`, so mocks without templates are never
///   rendered and a literal `{{` stays literal).
/// - State kept by `setState`/`when.state` becomes a WireMock scenario per
///   state key (`dev state <key>`) when its values are few and the changes
///   are `increment`, `reset` or a value; `response_order: sequence`
///   becomes a scenario per endpoint (`dev sequence <id>`); the forced
///   responses of mock scenarios become stubs of the scenario
///   `dev scenario`, whose state is the mock scenario's id.
/// - Anything else WireMock cannot express is listed in the result's
///   notes (and README.md).
final class DevMockWireMockExporter implements DevMockExporter {
  /// The exporter.
  const DevMockWireMockExporter();

  /// The Docker image, pinned (Docker Hub `wiremock/wiremock`, tag
  /// 3.13.2) so every export runs the same WireMock.
  static const String image = 'wiremock/wiremock:3.13.2';

  /// The Docker Compose project name of an export: `dev-mocks-<slug>` from
  /// the mocks' [name] (dev_mocks.yaml `name`), else the mocks folder
  /// [dir], so two apps' containers never replace each other.
  static String projectName(String? name, String dir) {
    String slug(String text) => text
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    var part = slug(name ?? '');
    if (part.isEmpty) {
      final folders = dir
          .replaceAll(r'\', '/')
          .split('/')
          .where((p) => p.isNotEmpty);
      part = slug(folders.isEmpty ? '' : folders.last);
    }
    return part.isEmpty ? 'dev-mocks' : 'dev-mocks-$part';
  }

  /// The WireMock scenario whose state is the active mock scenario.
  static const String forcedScenario = 'dev scenario';

  /// The WireMock scenario of the state [key].
  static String stateScenario(String key) => 'dev state $key';

  /// The WireMock scenario of a `sequence` endpoint.
  static String sequenceScenario(String endpointId) =>
      'dev sequence $endpointId';

  /// WireMock's first scenario state.
  static const String started = 'Started';

  /// The file listing how mock scenarios map to WireMock scenario states,
  /// read by `mock scenario` against WireMock.
  static const String exportFile = 'dev_export.json';

  /// How long a `timeout` fault waits in WireMock.
  static const int timeoutMillis = 120000;

  @override
  String get name => 'wiremock';

  @override
  String get description =>
      'WireMock 3 mappings, body files and docker-compose.yml.';

  @override
  String defaultOut(String dir) => '$dir/.generated/wiremock';

  @override
  bool get writesFile => false;

  @override
  DevMockExportResult export(DevMockExportInput input) =>
      _WireMockBuild(input).run();
}

final class _StateMachine {
  _StateMachine(this.key, this.initial, this.values, this.cap);

  final String key;
  final Object? initial;
  final List<Object?> values;

  /// The highest counter value, for increments; null for value states.
  final int? cap;

  String stateName(Object? value) => devMockLooseEquals(value, initial)
      ? DevMockWireMockExporter.started
      : '$key=$value';

  Object? apply(DevMockStateUpdate update, Object? current) {
    final next = update.apply(current, initial);
    final top = cap;
    if (top != null && next is num && next > top) return top;
    return next;
  }
}

final class _WireMockBuild {
  _WireMockBuild(this.input) : set = input.set, manifest = input.set.manifest;

  final DevMockExportInput input;
  final DevMockSet set;
  final DevMockManifest manifest;
  final List<String> notes = [];
  final Map<String, Object> files = {};
  final Map<String, _StateMachine?> machines = {};
  late final Map<String, Object?> initialState = _initialState();
  var priority = 10;

  static const JsonEncoder _json = JsonEncoder.withIndent('  ');

  DevMockExportResult run() {
    if (manifest.basePath.isNotEmpty) {
      notes.add(
        'basePath ${manifest.basePath}: stubs match paths with the prefix '
        'only (the in-app engine also accepts them without it).',
      );
    }
    final ordered = [...set.endpoints]
      ..sort((a, b) => _rank(a).compareTo(_rank(b)));
    for (final endpoint in ordered) {
      final mappings = _endpoint(endpoint);
      files['mappings/${endpoint.id}.json'] =
          '${_json.convert({'mappings': mappings})}\n';
    }
    final scenarios = _scenarios();
    files['mappings/_dev_unmatched.json'] =
        '${_json.convert({
          'mappings': [_unmatched()],
        })}\n';
    files['__files/.gitkeep'] = '';
    files['docker-compose.yml'] = _compose();
    files[DevMockWireMockExporter.exportFile] =
        '${_json.convert({'generator': 'dart run devscope:mock export wiremock', 'image': DevMockWireMockExporter.image, 'port': manifest.server.port, 'scenarios': scenarios, 'notes': notes})}\n';
    files['README.md'] = _readme(scenarios);
    return DevMockExportResult(files: files, notes: notes);
  }

  // Lower ranks answer first, as in the engine's router.
  static int _rank(DevMockEndpoint endpoint) {
    final route = endpoint.request;
    if (route.path == null) return 2;
    return route.isExact ? 0 : 1;
  }

  Map<String, Object?> _initialState() {
    final initial = <String, Object?>{};
    for (final endpoint in set.endpoints) {
      for (final response in endpoint.responses) {
        for (final key in response.setState.keys) {
          initial.putIfAbsent(key, () => 0);
        }
        for (final condition in response.when.state) {
          initial.putIfAbsent(condition.key, () => 0);
        }
      }
    }
    for (final endpoint in set.endpoints) {
      final key = endpoint.stateKey;
      if (key != null) initial[key] = endpoint.initialState ?? 0;
    }
    return initial;
  }

  // ---- Routes ------------------------------------------------------------

  List<Map<String, Object?>> _routes(DevMockEndpoint endpoint) {
    final route = endpoint.request;
    final url = <String, Object?>{};
    final base = manifest.basePath;
    final path = route.path;
    if (path != null) {
      final full = base.isEmpty ? path : '$base${path == '/' ? '' : path}';
      url[route.isExact ? 'urlPath' : 'urlPathTemplate'] = _escaped(full);
    } else {
      final pattern = route.pathPattern!;
      if (RegExp(r'[^\x00-\x7F]').hasMatch(pattern)) {
        notes.add(
          '${endpoint.id}: WireMock compares paths as sent (escaped), so its '
          'pathPattern does not match other scripts there.',
        );
      }
      url['urlPathPattern'] = base.isEmpty
          ? pattern
          : '${DevMockWireMockTemplates.quoteRegex(base)}(?:$pattern)';
    }
    final methods = route.isAnyMethod ? const ['ANY'] : route.methods;
    return [
      for (final method in methods) {'method': method, ...url},
    ];
  }

  /// [path] as a client sends it, its `{name}` parameters kept: WireMock
  /// compares the escaped path, while the mocks take `/ملف` too.
  static String _escaped(String path) => path
      .split('/')
      .map(
        (segment) => DevMockRoute.parseSegment(segment).isParam
            ? segment
            : Uri(path: '/$segment').path.substring(1),
      )
      .join('/');

  // ---- Endpoints ---------------------------------------------------------

  List<Map<String, Object?>> _endpoint(DevMockEndpoint endpoint) {
    final keys = <String>{
      for (final response in endpoint.responses) ...[
        ...response.setState.keys,
        for (final condition in response.when.state) condition.key,
      ],
    };
    final mappings = <Map<String, Object?>>[];
    final base = priority;
    priority += endpoint.responses.length + 1;

    if (endpoint.responseOrder == DevMockResponseOrder.sequence) {
      if (keys.isNotEmpty) {
        notes.add(
          '${endpoint.id}: sequence responses with state; the state is not '
          'exported.',
        );
      }
      final last = endpoint.responses.length - 1;
      for (final (index, response) in endpoint.responses.indexed) {
        mappings.addAll(
          _mappings(
            endpoint,
            response,
            priority: base,
            scenario: DevMockWireMockExporter.sequenceScenario(endpoint.id),
            required: index == 0
                ? DevMockWireMockExporter.started
                : 'call ${index + 1}',
            next: index < last ? 'call ${index + 2}' : null,
            seq: index < last ? index + 1 : null,
            withWhen: false,
          ),
        );
      }
      return mappings;
    }

    _StateMachine? machine;
    if (keys.length == 1) {
      machine = _machine(keys.single);
    } else if (keys.length > 1) {
      notes.add(
        '${endpoint.id}: uses several state keys (${keys.join(', ')}); a '
        'WireMock stub belongs to one scenario, so its state is not '
        'exported.',
      );
    }
    if (machine == null) {
      if (keys.isNotEmpty && keys.length == 1) {
        notes.add(
          '${endpoint.id}: the state ${keys.single} is not exported (see '
          'above); its `when.state` and `setState` are left out.',
        );
      }
      for (final (index, response) in endpoint.responses.indexed) {
        mappings.addAll(_mappings(endpoint, response, priority: base + index));
      }
      return mappings;
    }

    final stateMachine = machine;
    for (final value in stateMachine.values) {
      for (final (index, response) in endpoint.responses.indexed) {
        final holds = response.when.state.every(
          (condition) => condition.test(found: true, actual: value),
        );
        if (!holds) continue;
        final update = response.setState[stateMachine.key];
        final next = update == null ? value : stateMachine.apply(update, value);
        final required = stateMachine.stateName(value);
        final nextName = stateMachine.stateName(next);
        mappings.addAll(
          _mappings(
            endpoint,
            response,
            priority: base + index,
            scenario: DevMockWireMockExporter.stateScenario(stateMachine.key),
            required: required,
            next: nextName == required ? null : nextName,
            state: {stateMachine.key: next},
          ),
        );
      }
    }
    return mappings;
  }

  /// The state machine of [key], or null (with a note) when WireMock
  /// scenarios cannot hold it.
  _StateMachine? _machine(String key) {
    if (machines.containsKey(key)) return machines[key];
    final machine = _buildMachine(key);
    machines[key] = machine;
    return machine;
  }

  _StateMachine? _buildMachine(String key) {
    final initial = initialState[key];
    final updates = <DevMockStateUpdate>[];
    final constants = <Object?>[];
    for (final endpoint in set.endpoints) {
      for (final response in endpoint.responses) {
        final update = response.setState[key];
        if (update != null) updates.add(update);
        for (final condition in response.when.state) {
          if (condition.key != key) continue;
          for (final matcher in condition.matchers) {
            final expected = matcher.expected;
            if (expected is List) {
              constants.addAll(expected);
            } else {
              constants.add(expected);
            }
          }
        }
      }
    }
    final scenarioValues = [
      for (final scenario in set.scenarios)
        if (scenario.state.containsKey(key)) scenario.state[key],
    ];
    if (updates.any(
      (update) =>
          update.op == DevMockStateOp.decrement ||
          update.op == DevMockStateOp.add,
    )) {
      notes.add(
        'state $key: decrement and add have no WireMock scenario form; '
        'not exported.',
      );
      return null;
    }
    final values = <Object?>[
      initial,
      for (final update in updates)
        if (update.op == DevMockStateOp.set) update.value,
      ...scenarioValues,
    ];
    final counts = updates.any((u) => u.op == DevMockStateOp.increment);
    if (counts) {
      final numbers = <int>[];
      for (final value in [...values, ...constants]) {
        if (value is bool) continue;
        final number = value is int ? value : int.tryParse('$value');
        if (number == null || number < 0) {
          if (values.contains(value)) {
            notes.add(
              'state $key: counts up but also holds "$value"; not exported.',
            );
            return null;
          }
          continue;
        }
        numbers.add(number);
      }
      final cap = numbers.fold(0, (a, b) => a > b ? a : b) + 1;
      if (cap > 50) {
        notes.add('state $key: more than 50 values; not exported.');
        return null;
      }
      final start = initial is int ? initial : int.tryParse('$initial') ?? 0;
      return _StateMachine(key, start, [
        for (var value = 0; value <= cap; value++) value,
      ], cap);
    }
    final distinct = <Object?>[];
    for (final value in values) {
      if (!distinct.any((known) => devMockLooseEquals(known, value))) {
        distinct.add(value);
      }
    }
    return _StateMachine(key, initial, distinct, null);
  }

  // ---- Stubs -------------------------------------------------------------

  List<Map<String, Object?>> _mappings(
    DevMockEndpoint endpoint,
    DevMockResponse response, {
    required int priority,
    String? scenario,
    String? required,
    String? next,
    Map<String, Object?> state = const {},
    int? seq,
    bool withWhen = true,
  }) {
    final hasPathTemplate =
        endpoint.request.path != null && !endpoint.request.isExact;
    final context = DevMockWireMockTemplateContext(
      endpointId: endpoint.id,
      responseName: response.name,
      fake: manifest.fake,
      notes: notes,
      hasPathTemplate: hasPathTemplate,
      state: state,
      initialState: initialState,
      seq: seq,
    );
    final matching = withWhen
        ? _when(endpoint, response, hasPathTemplate)
        : const <String, Object?>{};
    final answer = _response(response, context);
    return [
      for (final route in _routes(endpoint))
        {
          'name': '${endpoint.id} / ${response.name}',
          'priority': priority,
          'scenarioName': ?scenario,
          if (scenario != null) 'requiredScenarioState': required,
          'newScenarioState': ?next,
          'request': {...route, ...matching},
          'response': answer,
          'metadata': {
            'dev': {'endpoint': endpoint.id, 'response': response.name},
          },
        },
    ];
  }

  Map<String, Object?> _when(
    DevMockEndpoint endpoint,
    DevMockResponse response,
    bool hasPathTemplate,
  ) {
    final when = response.when;
    final result = <String, Object?>{};
    void unsupported(String where) => notes.add(
      '${endpoint.id}/${response.name}: when.$where has no WireMock form; '
      'the stub is less strict than the mock.',
    );

    Map<String, Object?> patterns(
      List<DevMockCondition> conditions,
      String part, {
      bool orAbsent = false,
    }) {
      final map = <String, Object?>{};
      for (final condition in conditions) {
        final pattern = DevMockWireMockTemplates.pattern(
          condition.matchers,
          orAbsent: orAbsent,
        );
        if (pattern == null) {
          unsupported('$part.${condition.key}');
        } else {
          map[condition.key] = pattern;
        }
      }
      return map;
    }

    final query = patterns(when.query, 'query', orAbsent: true);
    if (query.isNotEmpty) result['queryParameters'] = query;
    final headers = patterns(when.headers, 'headers', orAbsent: true);
    if (headers.isNotEmpty) result['headers'] = headers;
    if (when.pathParams.isNotEmpty) {
      if (hasPathTemplate) {
        final params = patterns(when.pathParams, 'pathParams');
        if (params.isNotEmpty) result['pathParameters'] = params;
      } else {
        unsupported('pathParams (on a pathPattern route)');
      }
    }
    final bodyPatterns = <Map<String, Object?>>[];
    for (final condition in when.body) {
      final path = condition.bodyPath.toJsonPath();
      final matchers = condition.matchers;
      if (matchers.length == 1 &&
          matchers.single.op == DevMockMatchOp.present &&
          matchers.single.expected == true) {
        bodyPatterns.add({'matchesJsonPath': path});
        continue;
      }
      final presence = matchers.any(
        (m) => m.op == DevMockMatchOp.present || m.op == DevMockMatchOp.absent,
      );
      final pattern = presence
          ? null
          : DevMockWireMockTemplates.pattern(matchers);
      if (pattern == null) {
        unsupported('body.${condition.key}');
        continue;
      }
      bodyPatterns.add({
        'matchesJsonPath': {'expression': path, ...pattern},
      });
    }
    if (when.bodyText.isNotEmpty) {
      final pattern = DevMockWireMockTemplates.pattern(when.bodyText);
      if (pattern == null) {
        unsupported('bodyText');
      } else {
        bodyPatterns.add(pattern);
      }
    }
    if (bodyPatterns.isNotEmpty) result['bodyPatterns'] = bodyPatterns;
    return result;
  }

  Map<String, Object?> _response(
    DevMockResponse response,
    DevMockWireMockTemplateContext context,
  ) {
    final answer = <String, Object?>{};
    final status = response.status ?? manifest.defaults.status;
    final fault = response.fault;
    final delay = response.delay ?? manifest.defaults.delay;

    switch (fault) {
      case DevMockFault.connectionReset:
        return {'fault': 'CONNECTION_RESET_BY_PEER', ..._delay(delay)};
      case DevMockFault.offline:
        context.notes.add(
          '${context.endpointId}/${context.responseName}: fault offline is '
          'a connection reset in WireMock.',
        );
        return {'fault': 'CONNECTION_RESET_BY_PEER'};
      case DevMockFault.timeout:
        context.notes.add(
          '${context.endpointId}/${context.responseName}: fault timeout '
          'waits ${DevMockWireMockExporter.timeoutMillis ~/ 1000}s in '
          'WireMock (set the app\'s timeout below it).',
        );
        return {
          'status': status,
          'fixedDelayMilliseconds': DevMockWireMockExporter.timeoutMillis,
        };
      case DevMockFault.emptyResponse || null:
        break;
    }

    final templated = response.isTemplated;
    final rawBodyFile = response.bodyFile;
    final bodyFile = rawBodyFile == null
        ? null
        : devMockSafeRelativePath(rawBodyFile);
    final fileContent = bodyFile == null ? null : set.files[bodyFile];
    final needsTemplate =
        templated &&
        (response.headers.values.any(DevMockWireMockTemplates.hasTags) ||
            DevMockWireMockTemplates.hasTagsIn(response.body) ||
            (fileContent != null &&
                DevMockWireMockTemplates.hasTags(fileContent)));

    final headers = <String, String>{};
    void put(String name, String value) {
      headers.removeWhere((key, _) => key.toLowerCase() == name.toLowerCase());
      headers[name] = value;
    }

    for (final entry in manifest.defaults.headers.entries) {
      put(
        entry.key,
        needsTemplate
            ? DevMockWireMockTemplates.escapeLiteral(entry.value)
            : entry.value,
      );
    }
    for (final entry in response.headers.entries) {
      put(
        entry.key,
        needsTemplate
            ? DevMockWireMockTemplates.text(entry.value, context)
            : entry.value,
      );
    }

    answer['status'] = status;
    final body = response.body;
    var isJson = false;
    if (fault != DevMockFault.emptyResponse) {
      if (rawBodyFile != null) {
        if (bodyFile == null || fileContent == null) {
          context.notes.add(
            '${context.endpointId}/${context.responseName}: bodyFile '
            '$rawBodyFile is missing${bodyFile == null ? ' (it must be a '
                      'path inside the mocks folder, without "..")' : ''}.',
          );
        } else {
          isJson = bodyFile.endsWith('.json');
          files['__files/$bodyFile'] = needsTemplate
              ? _templatedFile(bodyFile, fileContent, context)
              : fileContent;
          answer['bodyFileName'] = bodyFile;
        }
      } else if (body is String) {
        answer['body'] = needsTemplate
            ? DevMockWireMockTemplates.text(body, context)
            : body;
      } else if (body != null) {
        isJson = true;
        if (needsTemplate) {
          answer['body'] = DevMockWireMockTemplates.json(body, context);
        } else {
          answer['jsonBody'] = body;
        }
      }
    }
    if (isJson && !headers.keys.any((k) => k.toLowerCase() == 'content-type')) {
      headers['Content-Type'] = 'application/json';
    }
    if (headers.isNotEmpty) answer['headers'] = headers;
    answer.addAll(_delay(delay));
    if (needsTemplate) answer['transformers'] = ['response-template'];
    return answer;
  }

  String _templatedFile(
    String path,
    String content,
    DevMockWireMockTemplateContext context,
  ) {
    if (path.endsWith('.json')) {
      try {
        return DevMockWireMockTemplates.json(jsonDecode(content), context);
      } on FormatException {
        // Not JSON after all: templated as text.
      }
    }
    return DevMockWireMockTemplates.text(content, context);
  }

  static Map<String, Object?> _delay(DevMockDelay? delay) {
    if (delay == null) return const {};
    if (delay.isFixed) {
      final millis = delay.min.inMilliseconds;
      return millis == 0 ? const {} : {'fixedDelayMilliseconds': millis};
    }
    return {
      'delayDistribution': {
        'type': 'uniform',
        'lower': delay.min.inMilliseconds,
        'upper': delay.max.inMilliseconds,
      },
    };
  }

  // ---- Scenarios ---------------------------------------------------------

  /// Stubs for the forced responses of each mock scenario, and the
  /// WireMock scenario states each mock scenario sets.
  Map<String, Object?> _scenarios() {
    final mappings = <Map<String, Object?>>[];
    final result = <String, Object?>{};
    for (final scenario in set.scenarios) {
      final states = <String, String>{};
      var forced = 0;
      for (final entry in scenario.force.entries) {
        final endpoint = set.endpoint(entry.key);
        final response = endpoint?.response(entry.value);
        if (endpoint == null || response == null) {
          notes.add(
            'scenario ${scenario.id}: force ${entry.key}: ${entry.value} '
            'names no response.',
          );
          continue;
        }
        forced++;
        mappings.addAll(
          _mappings(
            endpoint,
            response,
            priority: 1,
            scenario: DevMockWireMockExporter.forcedScenario,
            required: scenario.id,
            withWhen: false,
          ),
        );
      }
      if (forced > 0) {
        states[DevMockWireMockExporter.forcedScenario] = scenario.id;
      }
      for (final entry in scenario.state.entries) {
        final machine = _machine(entry.key);
        if (machine == null) {
          notes.add(
            'scenario ${scenario.id}: state ${entry.key} is not exported.',
          );
          continue;
        }
        final name = machine.stateName(entry.value);
        if (name != DevMockWireMockExporter.started) {
          states[DevMockWireMockExporter.stateScenario(entry.key)] = name;
        }
      }
      if (scenario.delay != null || scenario.fault != null) {
        notes.add(
          'scenario ${scenario.id}: its delay and fault apply to every call '
          'in the app and `mock serve`, not in WireMock.',
        );
      }
      result[scenario.id] = states;
    }
    files['mappings/_dev_scenarios.json'] =
        '${_json.convert({'mappings': mappings})}\n';
    return result;
  }

  Map<String, Object?> _unmatched() {
    final unmatched = manifest.unmatched;
    if (unmatched.kind == DevMockUnmatchedKind.proxy) {
      return {
        'name': 'unmatched: proxy',
        'priority': priority + 1000,
        'request': {'method': 'ANY', 'urlPattern': '.*'},
        'response': {'proxyBaseUrl': unmatched.proxyUrl},
      };
    }
    return {
      'name': 'unmatched: 404',
      'priority': priority + 1000,
      'request': {'method': 'ANY', 'urlPattern': '.*'},
      'response': {
        'status': 404,
        'headers': {'Content-Type': 'application/json'},
        'body':
            '{"error":"dev_mock_unmatched","message":"No mock matches '
            '{{request.method}} {{request.path}}. Add an endpoint for it."}',
        'transformers': ['response-template'],
      },
    };
  }

  // ---- Files -------------------------------------------------------------

  String _compose() {
    final server = manifest.server;
    final host = devMockDockerHost(server.host);
    if (InternetAddress.tryParse(
              server.host.replaceAll(RegExp(r'[\[\]]'), ''),
            ) ==
            null &&
        !devMockIsLoopbackHost(server.host)) {
      notes.add(
        'server.host ${server.host}: Docker publishes on IP addresses only, '
        'so WireMock answers on 127.0.0.1. Set the address instead.',
      );
    }
    final ports = host == '0.0.0.0' || devMockIsAnyIpv6(host)
        ? '${server.port}:8080'
        // An IPv6 address needs brackets, or its colons read as ports.
        : '${host.contains(':') && !host.startsWith('[') ? '[$host]' : host}'
              ':${server.port}:8080';
    final arguments = [
      '/docker-entrypoint.sh',
      '--local-response-templating',
      '--disable-gzip',
      if (server.cors) '--enable-stub-cors',
    ];
    final exposed = !devMockIsLoopbackHost(host);
    return '''
# GENERATED by `dart run devscope:mock export wiremock`. Do not edit:
# change the mocks and export again.
#
# Start: dart run devscope:mock start   (or: docker compose up -d)
# Stop:  dart run devscope:mock stop    (or: docker compose down)
${exposed ? '''#
# WARNING: server.host is $host, so other devices on the network can reach
# WireMock, including its admin API (/__admin: change stubs, shut down).
# Use it on trusted networks only.
''' : ''}name: ${DevMockWireMockExporter.projectName(manifest.name, input.dir)}
services:
  dev-mocks:
    image: ${DevMockWireMockExporter.image}
    ports:
      - "$ports"
    volumes:
      - ./mappings:/home/wiremock/mappings
      - ./__files:/home/wiremock/__files
    entrypoint: ${jsonEncode(arguments)}
''';
  }

  String _readme(Map<String, Object?> scenarios) {
    final port = manifest.server.port;
    final host = devMockDockerHost(manifest.server.host);
    final localUrl = devMockLocalUrl(host, port);
    final buffer = StringBuffer()
      ..writeln('# WireMock mocks (generated)')
      ..writeln()
      ..writeln(
        'Generated from `${input.dir}/` by '
        '`dart run devscope:mock export wiremock`. Do not edit: change '
        'the mocks and export again.',
      )
      ..writeln()
      ..writeln(
        '- Start: `dart run devscope:mock start` '
        '(`docker compose up -d` here)',
      )
      ..writeln('- Stop: `dart run devscope:mock stop`')
      ..writeln('- Base URL: `${devMockBaseUrl(host, port)}`')
      ..writeln('- Stubs: `$localUrl/__admin/mappings`')
      ..writeln('- Image: `${DevMockWireMockExporter.image}`')
      ..writeln(
        '- Admin API: `/__admin` has no password. It is reachable from '
        '${devMockIsLoopbackHost(host) ? 'this computer only (server.host '
                  '$host)' : 'every device on the network (server.host is '
                  '$host): use trusted networks only'}.',
      )
      ..writeln()
      ..writeln('## Scenarios')
      ..writeln()
      ..writeln(
        'Switch with `dart run devscope:mock scenario <id> --wiremock`. '
        'It resets every WireMock scenario, then sets:',
      )
      ..writeln();
    if (scenarios.isEmpty) buffer.writeln('(no scenarios)');
    for (final entry in scenarios.entries) {
      final states = entry.value as Map<String, String>;
      final sets = [
        for (final state in states.entries) '`${state.key}` → `${state.value}`',
      ];
      buffer.writeln(
        '- `${entry.key}`: ${sets.isEmpty ? 'nothing to set' : sets.join(', ')}',
      );
    }
    buffer
      ..writeln()
      ..writeln('## What WireMock cannot express')
      ..writeln();
    if (notes.isEmpty) buffer.writeln('Nothing: every mock is exported.');
    for (final note in notes) {
      buffer.writeln('- $note');
    }
    return buffer.toString();
  }
}
