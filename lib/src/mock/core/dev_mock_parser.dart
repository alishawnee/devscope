import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_json_path.dart';
import 'package:devscope/src/mock/core/dev_mock_manifest.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_paths.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_scenario.dart';
import 'package:devscope/src/mock/core/dev_mock_template.dart';
import 'package:meta/meta.dart' show internal;
import 'package:yaml/yaml.dart';

/// What parsing one file gave: the [value] (null when the file is unusable)
/// and every [issues] found.
final class DevMockParseResult<T extends Object> {
  /// A result of [value] with [issues].
  DevMockParseResult(
    this.value,
    List<DevMockIssue> issues, {
    this.writtenNumbers = const [],
  }) : issues = List.unmodifiable(issues);

  /// What was read; null when an error makes it unusable.
  final T? value;

  /// Errors, warnings and notes, in file order.
  final List<DevMockIssue> issues;

  /// The numbers that lost digits or a sign when read (`07701234567`), as
  /// they are written: for the privacy check, which sees only values.
  @internal
  final List<({String keyPath, int? line, String text})> writtenNumbers;

  /// Whether any issue is an error.
  bool get hasErrors => issues.any((issue) => issue.isError);
}

/// Reads and validates mock files: dev_mocks.yaml, endpoint and scenario
/// files, in YAML or JSON.
///
/// Every check reports a [DevMockIssue] that names the file, the line, the
/// key path, what is wrong and how to fix it. Parsing never throws.
abstract final class DevMockParser {
  /// The HTTP methods recognised without a warning.
  static const Set<String> _standardMethods = {
    'GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS', //
    DevMockRoute.anyMethod,
  };

  /// What an endpoint id may hold: letters, digits, `.`, `_` and `-`.
  @internal
  static final RegExp idPattern = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_.\-]*$');

  /// What a state key, fake key or path parameter name may hold.
  static final RegExp _namePattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  /// Reads dev_mocks.yaml from [content].
  static DevMockParseResult<DevMockManifest> manifest(
    String content, {
    String file = 'dev_mocks.yaml',
  }) {
    final reader = _Reader(file);
    final root = reader.load(content);
    if (root == null) return DevMockParseResult(null, reader.issues);
    return DevMockParseResult(reader.manifest(root), reader.issues);
  }

  /// Reads one endpoint file from [content].
  ///
  /// [defaultId] is the id when the file has none (see [idForFile]).
  /// When [fakeKeys] is given, `{{fake.<key>}}` must name one of them.
  static DevMockParseResult<DevMockEndpoint> endpoint(
    String content, {
    required String file,
    String? defaultId,
    Set<String>? fakeKeys,
  }) {
    final reader = _Reader(file, fakeKeys: fakeKeys);
    final root = reader.load(content);
    if (root == null) return DevMockParseResult(null, reader.issues);
    return DevMockParseResult(
      reader.endpoint(root, defaultId ?? idForFile(file)),
      reader.issues,
      writtenNumbers: reader.writtenNumbers,
    );
  }

  /// Reads one scenario file from [content]; its id is its file name.
  static DevMockParseResult<DevMockScenario> scenario(
    String content, {
    required String file,
  }) {
    final reader = _Reader(file);
    final root = reader.load(content);
    if (root == null) return DevMockParseResult(null, reader.issues);
    return DevMockParseResult(
      reader.scenario(root, scenarioIdForFile(file)),
      reader.issues,
      writtenNumbers: reader.writtenNumbers,
    );
  }

  /// The default id of the endpoint in [file]:
  /// `endpoints/auth/otp_request.yaml` is `auth.otp_request`.
  static String idForFile(String file) {
    var path = file.replaceAll(r'\', '/');
    if (path.startsWith('endpoints/')) path = path.substring(10);
    final dot = path.lastIndexOf('.');
    final slash = path.lastIndexOf('/');
    if (dot > slash) path = path.substring(0, dot);
    return path.replaceAll('/', '.');
  }

  /// The id of the scenario in [file]: its name without folder or
  /// extension.
  static String scenarioIdForFile(String file) {
    final name = file.replaceAll(r'\', '/').split('/').last;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  /// Checks the `{{…}}` tags of [text] like an endpoint file would, for
  /// text read elsewhere (a `bodyFile`). Issues are added to [issues].
  @internal
  static void checkTemplateText(
    String text, {
    required String file,
    required List<DevMockIssue> issues,
    String keyPath = '',
    Set<String>? fakeKeys,
  }) {
    final reader = _Reader(file, fakeKeys: fakeKeys);
    reader.checkTemplate(text, keyPath, null);
    issues.addAll(reader.issues);
  }

  /// The closest of [options] to [word], when it is a likely typo.
  @internal
  static String? suggest(String word, Iterable<String> options) {
    String? best;
    var bestDistance = 3;
    for (final option in options) {
      final distance = _distance(word.toLowerCase(), option.toLowerCase());
      if (distance < bestDistance) {
        best = option;
        bestDistance = distance;
      }
    }
    return best;
  }

  static int _distance(String a, String b) {
    if ((a.length - b.length).abs() > 3) return 99;
    var previous = List<int>.generate(b.length + 1, (index) => index);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        final deletion = previous[j] + 1;
        final insertion = current[j - 1] + 1;
        final substitution = previous[j - 1] + cost;
        var best = deletion < insertion ? deletion : insertion;
        if (substitution < best) best = substitution;
        current[j] = best;
      }
      previous = current;
    }
    return previous[b.length];
  }
}

/// Reads one file's YAML nodes into models, collecting issues.
final class _Reader {
  _Reader(this.file, {this.fakeKeys});

  final String file;
  final Set<String>? fakeKeys;
  final List<DevMockIssue> issues = [];
  final List<({String keyPath, int? line, String text})> writtenNumbers = [];

  int get _errorCount => issues.where((issue) => issue.isError).length;

  // ---------------------------------------------------------------- basics

  YamlNode? load(String content) {
    try {
      final node = loadYamlNode(content, sourceUrl: Uri.file(file));
      if (node is YamlScalar && node.value == null) {
        error(null, '', 'the file is empty. Add its content, or delete it.');
        return null;
      }
      return node;
    } on YamlException catch (exception) {
      final line = exception.span?.start.line;
      issues.add(
        DevMockIssue.error(
          file,
          '',
          'is not valid YAML or JSON: ${exception.message}. Check the '
              'indentation and quotes on that line.',
          line: line == null ? null : line + 1,
        ),
      );
      return null;
    }
  }

  int? _line(YamlNode? node) => node == null ? null : node.span.start.line + 1;

  void error(YamlNode? node, String path, String message) =>
      issues.add(DevMockIssue.error(file, path, message, line: _line(node)));

  void warning(YamlNode? node, String path, String message) =>
      issues.add(DevMockIssue.warning(file, path, message, line: _line(node)));

  static String join(String path, String key) =>
      path.isEmpty ? key : '$path.$key';

  static bool isName(String key) => DevMockParser._namePattern.hasMatch(key);

  /// [node]'s entries by key, or null (with an error) when it is not a map.
  Map<String, YamlNode>? map(YamlNode node, String path, String example) {
    if (node is! YamlMap) {
      error(
        node,
        path,
        'must be a map of `key: value` lines, got ${describe(node)}. '
        'Write e.g. $example.',
      );
      return null;
    }
    final entries = <String, YamlNode>{};
    for (final entry in node.nodes.entries) {
      final keyNode = entry.key as YamlNode;
      final key = keyNode.value;
      if (key is! String && key is! num && key is! bool) {
        error(
          keyNode,
          path,
          'has a key that is not text: ${describe(keyNode)}.',
        );
        continue;
      }
      entries['$key'] = entry.value;
    }
    return entries;
  }

  void allowOnly(
    Map<String, YamlNode> entries,
    Set<String> allowed,
    String path,
  ) {
    for (final entry in entries.entries) {
      if (allowed.contains(entry.key)) continue;
      final suggestion = DevMockParser.suggest(entry.key, allowed);
      final help = suggestion == null
          ? 'Known keys: ${allowed.join(', ')}.'
          : 'Did you mean "$suggestion"?';
      warning(
        entry.value,
        join(path, entry.key),
        'unknown key "${entry.key}", ignored. $help',
      );
    }
  }

  static String describe(YamlNode node) => switch (node) {
    YamlMap() => 'a map',
    YamlList() => 'a list',
    YamlScalar(value: null) => 'nothing (null)',
    YamlScalar(value: final String text) => 'the text "$text"',
    YamlScalar(:final value) => '${value.runtimeType} $value',
    _ => 'a ${node.runtimeType}',
  };

  /// [node] as plain Dart values: maps (in file order), lists, scalars.
  static Object? plain(YamlNode node) => switch (node) {
    YamlMap() => <String, Object?>{
      for (final entry in node.nodes.entries)
        '${(entry.key as YamlNode).value}': plain(entry.value),
    },
    YamlList() => [for (final item in node.nodes) plain(item)],
    _ => node.value,
  };

  String? string(YamlNode? node, String path, {bool allowNumbers = false}) {
    if (node == null) return null;
    final value = node.value;
    if (value is String) return value;
    if (allowNumbers && value is num) return _numberText(node, value);
    if (allowNumbers && value is bool) return '$value';
    error(node, path, 'must be text, got ${describe(node)}. Quote it.');
    return null;
  }

  /// A number as it is written: YAML reads `07700000001` and
  /// `+9647700000001` as numbers and drops the `0` and the `+`.
  static String _numberText(YamlNode node, num value) {
    final written = node.span.text.trim();
    return num.tryParse(written) == null ? '$value' : written;
  }

  /// Warns about the numbers in [node] that lose digits or a sign when
  /// read (`07700000001`): phones and codes written without quotes. Refuses
  /// `.inf` and `.nan`, which JSON cannot hold.
  void checkNumbers(YamlNode node, String path) {
    switch (node) {
      case YamlMap():
        for (final entry in node.nodes.entries) {
          final key = '${(entry.key as YamlNode).value}';
          checkNumbers(entry.value, join(path, key));
        }
      case YamlList():
        for (var index = 0; index < node.nodes.length; index++) {
          checkNumbers(node.nodes[index], '$path[$index]');
        }
      case YamlScalar(value: final num value) when !value.isFinite:
        error(
          node,
          path,
          '${node.span.text.trim()} is not a number JSON can hold. Write a '
          'finite number, or quote it.',
        );
      case YamlScalar(value: final num value):
        final written = _numberText(node, value);
        if (!RegExp(r'^(?:[+\-]?0\d+|\+\d+)$').hasMatch(written)) break;
        writtenNumbers.add((keyPath: path, line: _line(node), text: written));
        warning(
          node,
          path,
          '$written is read as the number $value. If it is a phone or a '
          'code, quote it: "$written".',
        );
      default:
        break;
    }
  }

  int? integer(
    YamlNode? node,
    String path, {
    int? min,
    int? max,
    String? hint,
  }) {
    if (node == null) return null;
    final value = node.value;
    if (value is! int ||
        (min != null && value < min) ||
        (max != null && value > max)) {
      final range = min != null && max != null ? ' from $min to $max' : '';
      error(
        node,
        path,
        'must be a whole number$range, got ${describe(node)}.'
        '${hint == null ? '' : ' $hint'}',
      );
      return null;
    }
    return value;
  }

  bool? boolean(YamlNode? node, String path) {
    if (node == null) return null;
    final value = node.value;
    if (value is bool) return value;
    error(node, path, 'must be true or false, got ${describe(node)}.');
    return null;
  }

  DevMockDelay? delay(YamlNode? node, String path) {
    if (node == null || node.value == null) return null;
    const hint = 'Write e.g. 300ms, 1.5s, 2m, or {min: 100ms, max: 800ms}.';
    if (node is YamlMap) {
      final entries = map(node, path, '{min: 100ms, max: 800ms}');
      if (entries == null) return null;
      allowOnly(entries, const {'min', 'max'}, path);
      final min = DevMockDurations.tryParse(entries['min']?.value);
      final max = DevMockDurations.tryParse(entries['max']?.value);
      if (min == null || max == null) {
        error(node, path, 'a delay range needs min and max durations. $hint');
        return null;
      }
      if (min > max) {
        error(node, path, 'min is longer than max. Swap them.');
        return null;
      }
      return DevMockDelay.range(min, max);
    }
    final duration = DevMockDurations.tryParse(node.value);
    if (duration == null) {
      error(node, path, 'is not a duration: ${describe(node)}. $hint');
      return null;
    }
    return DevMockDelay.fixed(duration);
  }

  DevMockFault? fault(YamlNode? node, String path) {
    if (node == null || node.value == null) return null;
    final name = string(node, path);
    if (name == null) return null;
    final fault = DevMockFault.byName(name);
    if (fault == null) {
      final names = DevMockFault.values.map((value) => value.name);
      final suggestion = DevMockParser.suggest(name, names);
      error(
        node,
        path,
        'unknown fault "$name". '
        '${suggestion == null ? '' : 'Did you mean "$suggestion"? '}'
        'Use one of: ${names.join(', ')}.',
      );
    }
    return fault;
  }

  void checkTemplate(String text, String path, YamlNode? node) {
    if (!DevMockTemplate.hasTags(text)) return;
    try {
      final template = DevMockTemplate.parse(text);
      final keys = fakeKeys;
      if (keys == null) return;
      for (final helper in template.helpers) {
        if (helper.helper == DevMockHelper.fake && !keys.contains(helper.key)) {
          final known = keys.isEmpty
              ? ''
              : ', or use one of: ${keys.join(', ')}';
          error(
            node,
            path,
            '{{fake.${helper.key}}} is not defined. Add `${helper.key}: …` '
            'under `fake:` in dev_mocks.yaml$known.',
          );
        }
      }
    } on DevMockTemplateException catch (exception) {
      error(node, path, 'bad template: ${exception.message}');
    }
  }

  void checkTemplatesIn(YamlNode node, String path) {
    switch (node) {
      case YamlMap():
        for (final entry in node.nodes.entries) {
          final key = '${(entry.key as YamlNode).value}';
          checkTemplatesIn(entry.value, join(path, key));
        }
      case YamlList():
        for (var index = 0; index < node.nodes.length; index++) {
          checkTemplatesIn(node.nodes[index], '$path[$index]');
        }
      case YamlScalar(value: final String text):
        checkTemplate(text, path, node);
      default:
        break;
    }
  }

  // -------------------------------------------------------------- manifest

  DevMockManifest? manifest(YamlNode root) {
    final entries = map(root, '', '`version: 1`');
    if (entries == null) return null;
    allowOnly(entries, const {
      'version', 'name', 'defaults', 'server', 'unmatched', 'redaction', //
      'fake', 'allow', 'basePath',
    }, '');

    final versionNode = entries['version'];
    if (versionNode == null) {
      error(root, 'version', 'is missing. Add `version: 1` at the top.');
      return null;
    }
    final version = integer(versionNode, 'version');
    if (version == null) return null;
    if (version != DevMockManifest.currentVersion) {
      error(
        versionNode,
        'version',
        'version $version is not supported: this devscope reads version '
            '${DevMockManifest.currentVersion}. Upgrade devscope, or write '
            'the mocks in version ${DevMockManifest.currentVersion}.',
      );
      return null;
    }

    var defaults = DevMockDefaults();
    final defaultsNode = entries['defaults'];
    if (defaultsNode != null && defaultsNode.value != null) {
      final values = map(defaultsNode, 'defaults', '{status: 200}');
      if (values != null) {
        allowOnly(values, const {'delay', 'status', 'headers'}, 'defaults');
        defaults = DevMockDefaults(
          status:
              integer(
                values['status'],
                'defaults.status',
                min: 100,
                max: 599,
              ) ??
              200,
          delay: delay(values['delay'], 'defaults.delay'),
          headers: headers(values['headers'], 'defaults.headers'),
        );
      }
    }

    var server = const DevMockServerSettings();
    final serverNode = entries['server'];
    if (serverNode != null && serverNode.value != null) {
      final values = map(serverNode, 'server', '{port: 8080}');
      if (values != null) {
        allowOnly(values, const {'port', 'host', 'cors'}, 'server');
        server = DevMockServerSettings(
          port:
              integer(values['port'], 'server.port', min: 0, max: 65535) ??
              8080,
          host: string(values['host'], 'server.host') ?? '127.0.0.1',
          cors: boolean(values['cors'], 'server.cors') ?? true,
        );
      }
    }

    final redactionNode = entries['redaction'];
    var redaction = DevMockRedactionMode.strict;
    if (redactionNode != null) {
      final name = string(redactionNode, 'redaction');
      final mode = name == null ? null : DevMockRedactionMode.byName(name);
      if (mode != null) {
        redaction = mode;
      } else if (name != null) {
        error(
          redactionNode,
          'redaction',
          'unknown mode "$name". Use strict, warn or off.',
        );
      }
    }

    final fake = <String, String>{};
    final fakeNode = entries['fake'];
    if (fakeNode != null && fakeNode.value != null) {
      final values = map(fakeNode, 'fake', '{phone: "964-7700000001"}');
      for (final entry in (values ?? const <String, YamlNode>{}).entries) {
        final path = 'fake.${entry.key}';
        if (!isName(entry.key)) {
          error(
            entry.value,
            path,
            'a fake key is a name (letters, digits, _), used as '
            '{{fake.<key>}}. Rename it.',
          );
          continue;
        }
        final value = string(entry.value, path, allowNumbers: true);
        if (value != null) fake[entry.key] = value;
      }
    }

    final allow = <String>[];
    final allowNode = entries['allow'];
    if (allowNode != null && allowNode.value != null) {
      if (allowNode is! YamlList) {
        error(allowNode, 'allow', 'must be a list of values: allow: ["…"].');
      } else {
        for (var index = 0; index < allowNode.nodes.length; index++) {
          final value = string(
            allowNode.nodes[index],
            'allow[$index]',
            allowNumbers: true,
          );
          if (value != null) allow.add(value);
        }
      }
    }

    var basePath = string(entries['basePath'], 'basePath') ?? '';
    if (basePath.isNotEmpty &&
        (!basePath.startsWith('/') ||
            basePath.endsWith('/') ||
            basePath.contains('?'))) {
      error(
        entries['basePath'],
        'basePath',
        '"$basePath" must start with "/" and not end with one, e.g. /api.',
      );
      basePath = '';
    }

    return DevMockManifest(
      version: version,
      name: string(entries['name'], 'name', allowNumbers: true),
      defaults: defaults,
      server: server,
      unmatched: unmatched(entries['unmatched']),
      redaction: redaction,
      fake: fake,
      allow: allow,
      basePath: basePath,
    );
  }

  DevMockUnmatched unmatched(YamlNode? node) {
    const fallback = DevMockUnmatched.passthrough();
    if (node == null || node.value == null) return fallback;
    const hint = 'Use passthrough, error, or {proxy: https://api.example.com}.';
    if (node is YamlMap) {
      final values = map(node, 'unmatched', '{proxy: https://api.example.com}');
      final proxyNode = values?['proxy'];
      final url = string(proxyNode, 'unmatched.proxy');
      if (values == null || values.length != 1 || url == null) {
        error(node, 'unmatched', 'a map here holds only proxy. $hint');
        return fallback;
      }
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !(uri.scheme == 'http' || uri.scheme == 'https') ||
          uri.host.isEmpty) {
        error(
          proxyNode,
          'unmatched.proxy',
          '"$url" is not an http(s) URL. Write e.g. https://api.example.com.',
        );
        return fallback;
      }
      return DevMockUnmatched.proxy(url);
    }
    final name = string(node, 'unmatched');
    switch (name) {
      case 'passthrough':
        return fallback;
      case 'error':
        return const DevMockUnmatched.error();
      case null:
        return fallback;
      default:
        error(node, 'unmatched', 'unknown policy "$name". $hint');
        return fallback;
    }
  }

  Map<String, String> headers(YamlNode? node, String path) {
    if (node == null || node.value == null) return const {};
    final values = map(node, path, '{Content-Type: application/json}');
    if (values == null) return const {};
    final result = <String, String>{};
    final seen = <String>{};
    for (final entry in values.entries) {
      final headerPath = join(path, entry.key);
      if (!seen.add(entry.key.toLowerCase())) {
        error(
          entry.value,
          headerPath,
          'the header "${entry.key}" is given twice (names ignore case). '
          'Keep one.',
        );
        continue;
      }
      final value = string(entry.value, headerPath, allowNumbers: true);
      if (value == null) continue;
      checkTemplate(value, headerPath, entry.value);
      if (RegExp(r'[^\t\x20-\x7E]').hasMatch(value)) {
        warning(
          entry.value,
          headerPath,
          'HTTP headers hold ASCII text only, so `mock serve` leaves this '
          'one out. Send the text in the body, or percent-encoded.',
        );
      }
      result[entry.key] = value;
    }
    return result;
  }

  // -------------------------------------------------------------- endpoint

  DevMockEndpoint? endpoint(YamlNode root, String defaultId) {
    final entries = map(
      root,
      '',
      '`request: {method: GET, path: /v1/items}` and `responses: [...]`',
    );
    if (entries == null) return null;
    allowOnly(entries, const {
      'id', 'description', 'request', 'response_order', 'responseOrder', //
      'state', 'initialState', 'responses',
    }, '');
    final errorsBefore = _errorCount;

    final idNode = entries['id'];
    var id = string(idNode, 'id', allowNumbers: true) ?? defaultId;
    if (!DevMockParser.idPattern.hasMatch(id)) {
      error(
        idNode,
        'id',
        '"$id" is not a valid id: use letters, digits, ".", "_" and "-", '
            'e.g. auth.otp_request.',
      );
      id = defaultId;
    }

    final requestNode = entries['request'];
    DevMockRoute? route;
    if (requestNode == null) {
      error(
        root,
        'request',
        'is missing. Add `request: {method: GET, path: /v1/items}`.',
      );
    } else {
      route = this.route(requestNode);
    }

    var order = DevMockResponseOrder.firstMatch;
    final orderNode = entries['response_order'] ?? entries['responseOrder'];
    if (orderNode != null) {
      final name = string(orderNode, 'response_order');
      final parsed = name == null ? null : DevMockResponseOrder.byName(name);
      if (parsed != null) {
        order = parsed;
      } else if (name != null) {
        error(
          orderNode,
          'response_order',
          'unknown order "$name". Use first-match or sequence.',
        );
      }
    }

    final stateNode = entries['state'];
    var stateKey = string(stateNode, 'state');
    if (stateKey != null && !isName(stateKey)) {
      error(
        stateNode,
        'state',
        '"$stateKey" is not a state key: use letters, digits and _, '
            'e.g. mpin_attempts.',
      );
      stateKey = null;
    }
    final initialNode = entries['initialState'];
    Object? initialState;
    if (initialNode != null) {
      if (initialNode is! YamlScalar) {
        error(
          initialNode,
          'initialState',
          'must be a number, text or bool, got ${describe(initialNode)}.',
        );
      } else {
        checkNumbers(initialNode, 'initialState');
        initialState = initialNode.value;
      }
      if (stateNode == null) {
        warning(
          initialNode,
          'initialState',
          'has no effect without `state: <key>`. Add the key, or remove it.',
        );
      }
    }

    final responses = <DevMockResponse>[];
    final responsesNode = entries['responses'];
    if (responsesNode == null) {
      error(
        root,
        'responses',
        'is missing. Add at least one, e.g. '
            '`responses: [{name: ok, status: 200, body: {}}]`.',
      );
    } else if (responsesNode is! YamlList || responsesNode.nodes.isEmpty) {
      error(
        responsesNode,
        'responses',
        'must be a non-empty list of responses (lines starting with "- ").',
      );
    } else {
      final names = <String>{};
      for (var index = 0; index < responsesNode.nodes.length; index++) {
        final response = this.response(
          responsesNode.nodes[index],
          'responses[$index]',
          index,
          route: route,
          stateKey: stateKey,
          order: order,
        );
        if (response == null) continue;
        if (!names.add(response.name)) {
          error(
            responsesNode.nodes[index],
            'responses[$index].name',
            'the name "${response.name}" is already used in this file. '
                'Response names must be unique: rename one.',
          );
          continue;
        }
        responses.add(response);
      }
    }

    if (_errorCount > errorsBefore || route == null || responses.isEmpty) {
      return null;
    }
    return DevMockEndpoint(
      id: id,
      file: file,
      description: string(entries['description'], 'description'),
      request: route,
      responseOrder: order,
      stateKey: stateKey,
      initialState: initialState,
      responses: responses,
    );
  }

  DevMockRoute? route(YamlNode node) {
    final entries = map(node, 'request', '{method: GET, path: /v1/items}');
    if (entries == null) return null;
    allowOnly(entries, const {'method', 'path', 'pathPattern'}, 'request');

    final methods = <String>[];
    void addMethod(YamlNode item, String path) {
      final method = string(item, path)?.toUpperCase();
      if (method == null) return;
      if (!RegExp(r'^[A-Z]+$').hasMatch(method)) {
        error(item, path, '"$method" is not an HTTP method. Write e.g. GET.');
        return;
      }
      if (!DevMockParser._standardMethods.contains(method)) {
        final suggestion =
            DevMockParser.suggest(method, DevMockParser._standardMethods) ??
            'GET';
        warning(
          item,
          path,
          '"$method" is not a standard method. Check the spelling, e.g. '
          '$suggestion.',
        );
      }
      if (methods.contains(method)) {
        warning(item, path, '"$method" is listed twice.');
        return;
      }
      methods.add(method);
    }

    final methodNode = entries['method'];
    if (methodNode == null) {
      error(
        node,
        'request.method',
        'is missing. Add e.g. `method: GET`, a list `[GET, HEAD]`, or ANY.',
      );
    } else if (methodNode is YamlList) {
      for (var index = 0; index < methodNode.nodes.length; index++) {
        addMethod(methodNode.nodes[index], 'request.method[$index]');
      }
      if (methodNode.nodes.isEmpty) {
        error(methodNode, 'request.method', 'is an empty list. Add a method.');
      }
    } else {
      addMethod(methodNode, 'request.method');
    }

    final pathNode = entries['path'];
    final patternNode = entries['pathPattern'];
    if ((pathNode == null) == (patternNode == null)) {
      error(
        node,
        'request',
        pathNode == null
            ? 'needs a path. Add `path: /v1/items` (with {name} parameters), '
                  'or `pathPattern: <regex>`.'
            : 'has both path and pathPattern. Keep one.',
      );
      return null;
    }
    String? path;
    String? pathPattern;
    if (pathNode != null) {
      path = string(pathNode, 'request.path');
      if (path != null && !_checkPath(path, pathNode)) path = null;
    } else {
      pathPattern = string(patternNode, 'request.pathPattern');
      if (pathPattern != null) {
        try {
          RegExp(pathPattern);
        } on FormatException catch (exception) {
          error(
            patternNode,
            'request.pathPattern',
            'is not a valid regular expression: ${exception.message}. '
                'Quote it with single quotes so backslashes stay as written.',
          );
          pathPattern = null;
        }
      }
    }
    if (methods.isEmpty || (path == null && pathPattern == null)) return null;
    return DevMockRoute(methods: methods, path: path, pathPattern: pathPattern);
  }

  bool _checkPath(String path, YamlNode node) {
    const key = 'request.path';
    if (!path.startsWith('/')) {
      error(node, key, '"$path" must start with "/", e.g. /$path.');
      return false;
    }
    if (path.contains('?') || path.contains('#')) {
      error(
        node,
        key,
        '"$path" holds a query or fragment. Keep only the path, and match '
        'the query with `when: {query: {…}}`.',
      );
      return false;
    }
    if (RegExp(r'\s').hasMatch(path)) {
      error(node, key, '"$path" holds a space. Encode it as %20.');
      return false;
    }
    final names = <String>{};
    for (final segment in DevMockRoute.splitPath(path)) {
      final parsed = DevMockRoute.parseSegment(segment);
      if (parsed.isParam) {
        if (!isName(parsed.text)) {
          error(
            node,
            key,
            '"{${parsed.text}}" is not a parameter name: use letters, '
            'digits and _.',
          );
          return false;
        }
        if (!names.add(parsed.text)) {
          error(
            node,
            key,
            'the parameter "{${parsed.text}}" appears twice. Rename one.',
          );
          return false;
        }
      } else if (segment.contains('{') || segment.contains('}')) {
        error(
          node,
          key,
          '"$segment": a parameter must be a whole segment, like '
          '/orders/{id}. For partial matches use pathPattern.',
        );
        return false;
      }
    }
    return true;
  }

  DevMockResponse? response(
    YamlNode node,
    String path,
    int index, {
    required DevMockRoute? route,
    required String? stateKey,
    required DevMockResponseOrder order,
  }) {
    final entries = map(node, path, '{name: ok, status: 200, body: {}}');
    if (entries == null) return null;
    allowOnly(entries, const {
      'name', 'description', 'status', 'when', 'headers', 'body', //
      'bodyFile', 'template', 'delay', 'setState', 'fault',
    }, path);

    final name =
        string(entries['name'], join(path, 'name'), allowNumbers: true) ??
        'response_${index + 1}';
    final status = integer(
      entries['status'],
      join(path, 'status'),
      min: 100,
      max: 599,
      hint: 'Write an HTTP status, e.g. 200.',
    );
    final template = boolean(entries['template'], join(path, 'template'));

    final bodyNode = entries['body'];
    final bodyFileNode = entries['bodyFile'];
    if (bodyNode != null && bodyFileNode != null) {
      error(
        node,
        path,
        'has both body and bodyFile. Keep one: bodyFile for large bodies.',
      );
    }
    Object? body;
    if (bodyNode != null && bodyNode.value != null) {
      body = plain(bodyNode);
      checkNumbers(bodyNode, join(path, 'body'));
      if (template != false) checkTemplatesIn(bodyNode, join(path, 'body'));
    }
    final rawBodyFile = string(bodyFileNode, join(path, 'bodyFile'));
    // Stored as the set keys its files (`/`, no `./`), so the lookup finds
    // `bodies\order.json` and `./bodies/order.json` too.
    final bodyFile = rawBodyFile == null
        ? null
        : devMockSafeRelativePath(rawBodyFile);
    if (rawBodyFile != null && bodyFile == null) {
      error(
        bodyFileNode,
        join(path, 'bodyFile'),
        '"$rawBodyFile" must be relative to the mocks folder, without "..", '
        '"~", ":" or a leading "/" (a "\\" counts as "/"), '
        'e.g. bodies/order.json.',
      );
    }

    final whenNode = entries['when'];
    final when = this.when(whenNode, join(path, 'when'), route);
    if (order == DevMockResponseOrder.sequence &&
        when != null &&
        !when.isEmpty) {
      error(
        whenNode,
        join(path, 'when'),
        'response_order: sequence picks responses by call count, so `when` '
        'is not used. Remove it, or use first-match.',
      );
    }

    final setState = <String, DevMockStateUpdate>{};
    final setStateNode = entries['setState'];
    final setStatePath = join(path, 'setState');
    if (setStateNode != null && setStateNode.value != null) {
      checkNumbers(setStateNode, setStatePath);
      if (setStateNode is YamlMap) {
        final values = map(setStateNode, setStatePath, '{otp: increment}');
        for (final entry in (values ?? const <String, YamlNode>{}).entries) {
          final keyPath = join(setStatePath, entry.key);
          if (!isName(entry.key)) {
            error(
              entry.value,
              keyPath,
              'is not a state key: use letters, digits and _.',
            );
            continue;
          }
          final update = stateUpdate(entry.value, keyPath);
          if (update != null) setState[entry.key] = update;
        }
      } else if (stateKey == null) {
        error(
          setStateNode,
          setStatePath,
          "a bare value changes the endpoint's state key, but the endpoint "
          'has none. Add `state: <key>` at the top, or write '
          '`setState: {<key>: ${setStateNode.value}}`.',
        );
      } else {
        final update = stateUpdate(setStateNode, setStatePath);
        if (update != null) setState[stateKey] = update;
      }
    }

    final fault = this.fault(entries['fault'], join(path, 'fault'));
    if (fault != null && fault != DevMockFault.emptyResponse) {
      final ignored = [
        if (bodyNode != null) 'body',
        if (bodyFileNode != null) 'bodyFile',
        if (entries['status'] != null) 'status',
        if (entries['headers'] != null) 'headers',
      ];
      if (ignored.isNotEmpty) {
        warning(
          entries['fault'],
          join(path, 'fault'),
          'fault ${fault.name} sends no response, so ${ignored.join(', ')} '
          '${ignored.length == 1 ? 'is' : 'are'} ignored. Remove '
          '${ignored.length == 1 ? 'it' : 'them'}, or use '
          'fault: emptyResponse.',
        );
      }
    }

    if (status != null &&
        fault == null &&
        devMockStatusHasNoBody(status) &&
        (body != null || bodyFile != null)) {
      warning(
        bodyNode ?? bodyFileNode,
        join(path, bodyNode == null ? 'bodyFile' : 'body'),
        'a $status answer has no body, so `mock serve` sends none. Remove '
        'it, or use another status.',
      );
    }

    return DevMockResponse(
      name: name,
      description: string(entries['description'], join(path, 'description')),
      status: status,
      when: when,
      headers: headers(entries['headers'], join(path, 'headers')),
      body: body,
      bodyFile: bodyFile,
      template: template,
      delay: delay(entries['delay'], join(path, 'delay')),
      setState: setState,
      fault: fault,
    );
  }

  DevMockStateUpdate? stateUpdate(YamlNode node, String path) {
    const hint =
        'Use increment, decrement, reset, a value, {add: <n>} or '
        '{set: <value>}.';
    if (node is YamlMap) {
      final values = map(node, path, '{add: 2}');
      if (values == null || values.length != 1) {
        error(node, path, 'a map here holds one of add or set. $hint');
        return null;
      }
      final MapEntry(:key, :value) = values.entries.single;
      if (key == 'set' && value is YamlScalar) {
        return DevMockStateUpdate(DevMockStateOp.set, value.value);
      }
      final amount = value.value;
      if (key == 'add' && amount is num) {
        return DevMockStateUpdate(DevMockStateOp.add, amount);
      }
      error(node, path, 'unknown change "$key: ${value.value}". $hint');
      return null;
    }
    if (node is! YamlScalar) {
      error(node, path, 'must be one change, got ${describe(node)}. $hint');
      return null;
    }
    return switch (node.value) {
      'increment' => const DevMockStateUpdate(DevMockStateOp.increment),
      'decrement' => const DevMockStateUpdate(DevMockStateOp.decrement),
      'reset' => const DevMockStateUpdate(DevMockStateOp.reset),
      final Object? value => DevMockStateUpdate(DevMockStateOp.set, value),
    };
  }

  // ------------------------------------------------------------------ when

  DevMockWhen? when(YamlNode? node, String path, DevMockRoute? route) {
    if (node == null || node.value == null) return null;
    final entries = map(node, path, '{query: {lang: ar}}');
    if (entries == null) return null;
    allowOnly(entries, const {
      'query', 'headers', 'body', 'bodyText', 'pathParams', 'state', //
    }, path);
    checkNumbers(node, path);

    List<DevMockCondition> section(String name, {bool nested = false}) {
      final sectionNode = entries[name];
      if (sectionNode == null || sectionNode.value == null) return const [];
      final sectionPath = join(path, name);
      final values = map(sectionNode, sectionPath, '{key: value}');
      if (values == null) return const [];
      final conditions = <DevMockCondition>[];
      for (final entry in values.entries) {
        _conditions(
          entry.key,
          entry.value,
          join(sectionPath, entry.key),
          nested: nested,
          into: conditions,
        );
      }
      return conditions;
    }

    final pathParams = section('pathParams');
    if (route != null) {
      final names = route.paramNames.toSet();
      for (final condition in pathParams) {
        if (names.contains(condition.key)) continue;
        final help = names.isEmpty
            ? 'Add {${condition.key}} to request.path.'
            : 'Use one of: ${names.join(', ')}.';
        error(
          entries['pathParams'],
          join(path, 'pathParams.${condition.key}'),
          'the path has no parameter "${condition.key}". $help',
        );
      }
    }

    var bodyText = const <DevMockMatcher>[];
    final bodyTextNode = entries['bodyText'];
    if (bodyTextNode != null && bodyTextNode.value != null) {
      bodyText = matchers(bodyTextNode, join(path, 'bodyText')) ?? const [];
    }

    return DevMockWhen(
      query: section('query'),
      headers: section('headers'),
      body: section('body', nested: true),
      bodyText: bodyText,
      pathParams: pathParams,
      state: section('state'),
    );
  }

  /// Reads the condition on [key]; in a body, a map of non-check keys is a
  /// nested object (`user: {id: 1}` is `user.id: 1`).
  void _conditions(
    String key,
    YamlNode node,
    String path, {
    required bool nested,
    required List<DevMockCondition> into,
  }) {
    if (nested) {
      try {
        DevMockJsonPath.parse(key);
      } on FormatException catch (exception) {
        error(node, path, 'is not a body path: ${exception.message}.');
        return;
      }
      if (node is YamlMap && node.nodes.isNotEmpty) {
        final children = [
          for (final entry in node.nodes.entries)
            ('${(entry.key as YamlNode).value}', entry.value),
        ];
        final isNested = children.every(
          (child) => DevMockMatchOp.byName(child.$1) == null,
        );
        if (isNested) {
          for (final (childKey, childNode) in children) {
            final childPath = childKey.startsWith('[')
                ? '$key$childKey'
                : '$key.$childKey';
            _conditions(
              childPath,
              childNode,
              '$path.$childKey',
              nested: true,
              into: into,
            );
          }
          return;
        }
      }
    }
    final parsed = matchers(node, path);
    if (parsed != null) into.add(DevMockCondition(key, parsed));
  }

  List<DevMockMatcher>? matchers(YamlNode node, String path) {
    if (node is YamlList) {
      error(
        node,
        path,
        'a list is not a condition. To accept several values write '
        '{oneOf: [...]}; to compare a whole list write {equals: [...]}.',
      );
      return null;
    }
    if (node is! YamlMap) {
      return [DevMockMatcher(DevMockMatchOp.equals, node.value)];
    }
    final values = map(node, path, '{equals: 1}');
    if (values == null) return null;
    if (values.isEmpty) {
      error(
        node,
        path,
        'is an empty map. Write a check, e.g. {present: true}.',
      );
      return null;
    }
    final opNames = DevMockMatchOp.values.map((value) => value.yamlName);
    final result = <DevMockMatcher>[];
    for (final entry in values.entries) {
      final opPath = join(path, entry.key);
      final op = DevMockMatchOp.byName(entry.key);
      if (op == null) {
        final suggestion = DevMockParser.suggest(entry.key, opNames);
        error(
          entry.value,
          opPath,
          'unknown check "${entry.key}". '
          '${suggestion == null ? '' : 'Did you mean "$suggestion"? '}'
          'Use one of: ${opNames.join(', ')}.',
        );
        continue;
      }
      final value = plain(entry.value);
      final problem = _matcherProblem(op, value);
      if (problem != null) {
        error(entry.value, opPath, problem);
        continue;
      }
      result.add(DevMockMatcher(op, value));
    }
    return result.length == values.length ? result : null;
  }

  static String? _matcherProblem(DevMockMatchOp op, Object? value) {
    switch (op) {
      case DevMockMatchOp.matches:
      case DevMockMatchOp.notMatches:
        if (value is! String) return 'must be a regular expression in quotes.';
        try {
          RegExp(value);
        } on FormatException catch (exception) {
          return 'is not a valid regular expression: ${exception.message}. '
              'Quote it with single quotes so backslashes stay as written.';
        }
        return null;
      case DevMockMatchOp.present:
      case DevMockMatchOp.absent:
        return value is bool ? null : 'must be true or false.';
      case DevMockMatchOp.oneOf:
        return value is List && value.isNotEmpty
            ? null
            : 'must be a non-empty list, e.g. oneOf: [a, b].';
      case DevMockMatchOp.lessThan:
      case DevMockMatchOp.greaterThan:
        return value is num
            ? null
            : 'must be a number, e.g. ${op.yamlName}: 3.';
      case DevMockMatchOp.equals:
      case DevMockMatchOp.notEquals:
      case DevMockMatchOp.contains:
        return null;
    }
  }

  // -------------------------------------------------------------- scenario

  DevMockScenario? scenario(YamlNode root, String id) {
    final entries = map(root, '', '`name: Happy path`');
    if (entries == null) return null;
    allowOnly(entries, const {
      'name', 'description', 'state', 'force', 'delay', 'fault', //
    }, '');
    final errorsBefore = _errorCount;

    final state = <String, Object?>{};
    final stateNode = entries['state'];
    if (stateNode != null && stateNode.value != null) {
      final values = map(stateNode, 'state', '{mpin_attempts: 3}');
      for (final entry in (values ?? const <String, YamlNode>{}).entries) {
        if (entry.value is! YamlScalar) {
          error(
            entry.value,
            'state.${entry.key}',
            'must be a number, text or bool.',
          );
          continue;
        }
        checkNumbers(entry.value, 'state.${entry.key}');
        state[entry.key] = entry.value.value;
      }
    }

    final force = <String, String>{};
    final forceNode = entries['force'];
    if (forceNode != null && forceNode.value != null) {
      final values = map(forceNode, 'force', '{auth.mpin_confirm: locked}');
      for (final entry in (values ?? const <String, YamlNode>{}).entries) {
        final name = string(
          entry.value,
          'force.${entry.key}',
          allowNumbers: true,
        );
        if (name != null) force[entry.key] = name;
      }
    }

    final scenario = DevMockScenario(
      id: id,
      file: file,
      name: string(entries['name'], 'name', allowNumbers: true),
      description: string(entries['description'], 'description'),
      state: state,
      force: force,
      delay: delay(entries['delay'], 'delay'),
      fault: fault(entries['fault'], 'fault'),
    );
    return _errorCount > errorsBefore ? null : scenario;
  }
}
