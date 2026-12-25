import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_request.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_result.dart';
import 'package:devscope/src/mock/core/dev_mock_router.dart';
import 'package:devscope/src/mock/core/dev_mock_scenario.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';
import 'package:devscope/src/mock/core/dev_mock_template.dart';

/// Answers requests from a [DevMockSet]: finds the endpoint, picks the
/// response, renders its templates and keeps the mock state.
///
/// Pure Dart and synchronous: the Dio interceptor, the mock server and
/// tests share it. Deterministic for a given [clock] and [random], so a
/// test can pin `{{now}}`, `{{uuid}}` and random delays.
///
/// ```dart
/// final engine = DevMockEngine(DevMockSet.load(files));
/// final result = engine.handle(
///   DevMockRequest(method: 'GET', path: '/v1/products'),
/// );
/// ```
///
/// Matching: exact paths first, then `{param}` paths, then `pathPattern`s;
/// among those, the first endpoint that allows the method and has a
/// response to give. A forced response wins over `when`. When no endpoint
/// answers, the `unmatched:` policy applies.
///
/// State changes ([activateScenario], [forceResponse], [resetState], each
/// handled request) notify [addListener] listeners; every request is also
/// added to [events] and [recentEvents].
final class DevMockEngine {
  /// An engine over [mockSet].
  ///
  /// [clock] and [random] default to the real time and a random seed.
  /// [unmatched] overrides dev_mocks.yaml's policy (the app's config may).
  /// [maxRecentEvents] bounds [recentEvents].
  DevMockEngine(
    DevMockSet mockSet, {
    DateTime Function()? clock,
    Random? random,
    DevMockUnmatched? unmatched,
    this.maxRecentEvents = 200,
  }) : _clock = clock ?? DateTime.now,
       _random = random ?? Random(),
       _unmatchedOverride = unmatched {
    _install(mockSet);
    _state.addAll(_initialState);
  }

  final DateTime Function() _clock;
  final Random _random;
  final DevMockUnmatched? _unmatchedOverride;

  /// How many events [recentEvents] keeps.
  final int maxRecentEvents;

  late DevMockSet _set;
  late DevMockRouter _router;
  late Map<String, Object?> _initialState;
  final Map<String, Object?> _state = {};
  final Map<String, int> _calls = {};
  final Map<String, String> _forced = {};
  DevMockScenario? _scenario;
  Map<String, String> _scenarioForced = const {};
  final Expando<_CompiledResponse> _compiled = Expando();
  final ListQueue<DevMockEvent> _recent = ListQueue();
  final StreamController<DevMockEvent> _events =
      StreamController<DevMockEvent>.broadcast();
  final List<void Function()> _listeners = [];

  /// The mocks served.
  DevMockSet get mockSet => _set;

  /// Issues found reading [mockSet].
  List<DevMockIssue> get issues => _set.issues;

  /// The policy for requests no endpoint answers.
  DevMockUnmatched get unmatched =>
      _unmatchedOverride ?? _set.manifest.unmatched;

  /// The active scenario, or null.
  DevMockScenario? get activeScenario => _scenario;

  /// Responses forced with [forceResponse]: endpoint id to response name.
  /// Scenario forces are not included.
  Map<String, String> get forcedResponses => Map.unmodifiable(_forced);

  /// The response forced for [endpointId] now (by [forceResponse], or by
  /// the active scenario), or null.
  String? forcedResponseFor(String endpointId) =>
      _forced[endpointId] ?? _scenarioForced[endpointId];

  /// The current state values.
  Map<String, Object?> get state => Map.unmodifiable(_state);

  /// Every request handled, as it is handled.
  Stream<DevMockEvent> get events => _events.stream;

  /// The last [maxRecentEvents] events, oldest first.
  List<DevMockEvent> get recentEvents => List.unmodifiable(_recent);

  /// Calls [listener] after every change: a request handled, a scenario,
  /// a forced response, state, or a new set.
  void addListener(void Function() listener) => _listeners.add(listener);

  /// Stops calling [listener].
  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  /// Serves [mockSet] from now on, for a reload. State values, call counts
  /// and forced responses are kept when [keepState] (forces naming a
  /// response that no longer exists are dropped); the active scenario is
  /// kept when the new set still has it.
  void load(DevMockSet mockSet, {bool keepState = true}) {
    final scenarioId = _scenario?.id;
    _install(mockSet);
    _forced.removeWhere(
      (id, name) => !keepState || _set.endpoint(id)?.response(name) == null,
    );
    if (!keepState) {
      _calls.clear();
      _state
        ..clear()
        ..addAll(_initialState);
    } else {
      for (final entry in _initialState.entries) {
        _state.putIfAbsent(entry.key, () => entry.value);
      }
    }
    final scenario = scenarioId == null ? null : _set.scenario(scenarioId);
    _scenario = scenario;
    _scenarioForced = scenario == null ? const {} : _resolveForces(scenario);
    _notify();
  }

  void _install(DevMockSet mockSet) {
    _set = mockSet;
    _router = DevMockRouter(mockSet.endpoints);
    final initial = <String, Object?>{};
    for (final endpoint in mockSet.endpoints) {
      for (final response in endpoint.responses) {
        for (final key in response.setState.keys) {
          initial.putIfAbsent(key, () => 0);
        }
        for (final condition in response.when.state) {
          initial.putIfAbsent(condition.key, () => 0);
        }
      }
    }
    for (final endpoint in mockSet.endpoints) {
      final key = endpoint.stateKey;
      if (key != null) initial[key] = endpoint.initialState ?? 0;
    }
    _initialState = initial;
  }

  /// Starts the scenario [id] (its id or name): state is reset to the
  /// initial values plus the scenario's, call counts restart, and its
  /// forced responses, delay and fault apply. Null stops the scenario and
  /// resets state.
  ///
  /// Throws an [ArgumentError] for an unknown scenario.
  void activateScenario(String? id) {
    DevMockScenario? scenario;
    if (id != null) {
      scenario = _set.scenario(id);
      if (scenario == null) {
        throw ArgumentError.value(
          id,
          'id',
          'No such scenario. Known: '
              '${_set.scenarios.map((s) => s.id).join(', ')}',
        );
      }
    }
    _scenario = scenario;
    _scenarioForced = scenario == null ? const {} : _resolveForces(scenario);
    _resetState();
    _notify();
  }

  Map<String, String> _resolveForces(DevMockScenario scenario) {
    final forced = <String, String>{};
    for (final entry in scenario.force.entries) {
      final endpoint = _set.endpoint(entry.key);
      if (endpoint != null && endpoint.response(entry.value) != null) {
        forced[endpoint.id] = entry.value;
      }
    }
    return forced;
  }

  /// Forces [endpoint] (its id, or `METHOD /path`) to answer with the
  /// response named [responseName]; null removes the force. Wins over the
  /// scenario's force.
  ///
  /// Throws an [ArgumentError] for an unknown endpoint or response.
  void forceResponse(String endpoint, String? responseName) {
    final found = _set.endpoint(endpoint);
    if (found == null) {
      throw ArgumentError.value(endpoint, 'endpoint', 'No such endpoint');
    }
    if (responseName == null) {
      _forced.remove(found.id);
    } else {
      if (found.response(responseName) == null) {
        throw ArgumentError.value(
          responseName,
          'responseName',
          'No such response in ${found.id}. Known: '
              '${found.responses.map((r) => r.name).join(', ')}',
        );
      }
      _forced[found.id] = responseName;
    }
    _notify();
  }

  /// Removes every [forceResponse] force (not the scenario's).
  void clearForcedResponses() {
    _forced.clear();
    _notify();
  }

  /// Sets the state [key] to [value].
  void setState(String key, Object? value) {
    _state[key] = value;
    _notify();
  }

  /// State back to the initial values plus the active scenario's; call
  /// counts (`{{seq}}`, `sequence`) restart.
  void resetState() {
    _resetState();
    _notify();
  }

  void _resetState() {
    _calls.clear();
    _state
      ..clear()
      ..addAll(_initialState)
      ..addAll(_scenario?.state ?? const {});
  }

  /// Answers [request], or returns null to let it through (no endpoint
  /// matched and the policy is `passthrough` or `proxy`).
  DevMockResult? handle(DevMockRequest request) {
    final result = _handle(request);
    final event = DevMockEvent(
      time: _clock(),
      request: request,
      result: result,
    );
    _recent.addLast(event);
    while (_recent.length > maxRecentEvents) {
      _recent.removeFirst();
    }
    if (_events.hasListener) _events.add(event);
    _notify();
    return result;
  }

  DevMockResult? _handle(DevMockRequest request) {
    final path = _stripBasePath(request.path);
    final decoded = request.decodedBody;
    for (final match in _router.match(path)) {
      final endpoint = match.endpoint;
      if (!endpoint.request.allowsMethod(request.method)) continue;
      final input = DevMockWhenInput(
        query: request.queryValues,
        headers: request.headers,
        body: decoded.value,
        hasBody: decoded.found,
        bodyText: request.bodyText,
        pathParams: match.pathParams,
        state: _state,
      );
      final picked = _pick(endpoint, input);
      if (picked == null) continue;
      return _answer(request, path, endpoint, picked.$1, picked.$2, match);
    }
    return switch (unmatched.kind) {
      DevMockUnmatchedKind.error => _unmatchedResult(request),
      _ => null,
    };
  }

  String _stripBasePath(String path) {
    final base = _set.manifest.basePath;
    if (base.isEmpty) return path;
    if (path == base) return '/';
    if (path.startsWith('$base/')) return path.substring(base.length);
    return path;
  }

  /// The response [endpoint] gives, and whether it was forced.
  (DevMockResponse, bool)? _pick(
    DevMockEndpoint endpoint,
    DevMockWhenInput input,
  ) {
    final forcedName = forcedResponseFor(endpoint.id);
    if (forcedName != null) {
      final forced = endpoint.response(forcedName);
      if (forced != null) return (forced, true);
    }
    switch (endpoint.responseOrder) {
      case DevMockResponseOrder.sequence:
        final calls = _calls[endpoint.id] ?? 0;
        final responses = endpoint.responses;
        return (responses[min(calls, responses.length - 1)], false);
      case DevMockResponseOrder.firstMatch:
        for (final response in endpoint.responses) {
          if (response.when.test(input)) return (response, false);
        }
        return null;
    }
  }

  DevMockResult _answer(
    DevMockRequest request,
    String path,
    DevMockEndpoint endpoint,
    DevMockResponse response,
    bool forced,
    DevMockRouteMatch match,
  ) {
    final seq = (_calls[endpoint.id] ?? 0) + 1;
    _calls[endpoint.id] = seq;
    for (final entry in response.setState.entries) {
      _state[entry.key] = entry.value.apply(
        _state[entry.key],
        _initialState[entry.key],
      );
    }

    final manifest = _set.manifest;
    final scenario = _scenario;
    final delay =
        (scenario?.delay ?? response.delay ?? manifest.defaults.delay)?.sample(
          _random,
        ) ??
        Duration.zero;
    final fault = scenario?.fault ?? response.fault;
    final status = response.status ?? manifest.defaults.status;
    final base = DevMockResult(
      status: status,
      headers: const {},
      delay: delay,
      fault: fault,
      endpointId: endpoint.id,
      responseName: response.name,
      isForced: forced,
      scenarioId: scenario?.id,
      pathParams: match.pathParams,
    );
    if (fault != null && fault != DevMockFault.emptyResponse) return base;

    final context = DevMockTemplateContext(
      now: _clock(),
      random: _random,
      method: request.method,
      path: path,
      pathParams: match.pathParams,
      query: request.queryValues,
      headers: request.headers,
      body: request.decodedBody.found
          ? request.decodedBody.value
          : request.bodyText,
      state: Map.unmodifiable(_state),
      fake: manifest.fake,
      seq: seq,
    );
    final compiled = _compile(response);

    final headers = <String, String>{};
    void putHeader(String name, String value) {
      headers.removeWhere((key, _) => key.toLowerCase() == name.toLowerCase());
      headers[name] = value;
    }

    for (final entry in manifest.defaults.headers.entries) {
      putHeader(entry.key, entry.value);
    }
    for (final entry in compiled.headers.entries) {
      putHeader(entry.key, entry.value.render(context));
    }

    String? body;
    Object? json;
    if (fault == null) {
      final rendered = compiled.body?.render(context);
      if (rendered != null) {
        if (rendered.isJson) {
          json = rendered.value;
          body = jsonEncode(json);
          if (!headers.keys.any((k) => k.toLowerCase() == 'content-type')) {
            headers['Content-Type'] = 'application/json';
          }
        } else {
          body = rendered.value as String;
        }
      }
    }
    return DevMockResult(
      status: status,
      headers: headers,
      body: body,
      json: json,
      delay: delay,
      fault: fault,
      endpointId: endpoint.id,
      responseName: response.name,
      isForced: forced,
      scenarioId: scenario?.id,
      pathParams: match.pathParams,
    );
  }

  DevMockResult _unmatchedResult(DevMockRequest request) {
    final json = {
      'error': 'dev_mock_unmatched',
      'message':
          'No mock matches ${request.method} ${request.path}. Add an '
          'endpoint for it, or set `unmatched: passthrough`.',
    };
    return DevMockResult(
      status: 404,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(json),
      json: json,
      delay: Duration.zero,
      isUnmatched: true,
      scenarioId: _scenario?.id,
    );
  }

  _CompiledResponse _compile(DevMockResponse response) =>
      _compiled[response] ??= _CompiledResponse.compile(response, _set);

  /// Stops [events]; the engine must not be used afterwards.
  void dispose() {
    _listeners.clear();
    unawaited(_events.close());
  }
}

/// A response's templates, parsed once.
final class _CompiledResponse {
  _CompiledResponse(this.headers, this.body);

  factory _CompiledResponse.compile(DevMockResponse response, DevMockSet set) {
    final templated = response.isTemplated;
    final headers = {
      for (final entry in response.headers.entries)
        entry.key: _template(entry.value, templated),
    };
    _BodyNode? body;
    final bodyFile = response.bodyFile;
    if (bodyFile != null) {
      final content = set.files[bodyFile] ?? '';
      Object? decoded;
      var isJson = false;
      if (bodyFile.endsWith('.json')) {
        try {
          decoded = jsonDecode(content);
          isJson = true;
        } on FormatException {
          isJson = false;
        }
      }
      body = isJson
          ? _BodyNode.json(decoded, templated)
          : _BodyNode.text(_template(content, templated));
    } else if (response.body case final Object value) {
      body = value is String
          ? _BodyNode.text(_template(value, templated))
          : _BodyNode.json(value, templated);
    }
    return _CompiledResponse(headers, body);
  }

  final Map<String, DevMockTemplate> headers;
  final _BodyNode? body;

  static DevMockTemplate _template(String text, bool templated) {
    if (templated && DevMockTemplate.hasTags(text)) {
      try {
        return DevMockTemplate.parse(text);
      } on DevMockTemplateException {
        // Reported by validation; served as written.
      }
    }
    return DevMockTemplate.parse(text.replaceAll('{{', r'\{{'));
  }
}

/// A body: JSON with template strings, or a text template.
final class _BodyNode {
  _BodyNode.text(DevMockTemplate this.text) : json = null;

  _BodyNode.json(Object? value, bool templated)
    : text = null,
      json = _compileJson(value, templated);

  final DevMockTemplate? text;
  final Object? json;

  static Object? _compileJson(Object? value, bool templated) => switch (value) {
    final String string =>
      templated && DevMockTemplate.hasTags(string)
          ? _CompiledResponse._template(string, true)
          : string,
    final Map<Object?, Object?> map => {
      for (final entry in map.entries)
        '${entry.key}': _compileJson(entry.value, templated),
    },
    final List<Object?> list => [
      for (final item in list) _compileJson(item, templated),
    ],
    _ => value,
  };

  ({bool isJson, Object? value}) render(DevMockTemplateContext context) {
    final template = text;
    if (template != null) {
      return (isJson: false, value: template.render(context));
    }
    return (isJson: true, value: _renderJson(json, context));
  }

  static Object? _renderJson(Object? value, DevMockTemplateContext context) =>
      switch (value) {
        final DevMockTemplate template => template.renderValue(context),
        final Map<String, Object?> map => {
          for (final entry in map.entries)
            entry.key: _renderJson(entry.value, context),
        },
        final List<Object?> list => [
          for (final item in list) _renderJson(item, context),
        ],
        _ => value,
      };
}
