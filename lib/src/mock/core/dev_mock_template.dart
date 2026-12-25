import 'dart:convert';
import 'dart:math';

import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_json_path.dart';

/// The helpers a mock template can use: `{{now}}`, `{{uuid}}`,
/// `{{randomInt}}`, `{{seq}}`, `{{request.…}}`, `{{state.…}}`,
/// `{{fake.…}}`.
enum DevMockHelper {
  /// The current time: `{{now}}`, `{{now plus=5m}}`, `{{now minus=1d}}`,
  /// `{{now format=epochMillis}}` (also `epochSeconds`, default `iso`).
  now,

  /// A random version 4 UUID.
  uuid,

  /// A random integer, both bounds included: `{{randomInt min=1 max=9}}`
  /// (default 0 to 100).
  randomInt,

  /// How many times this endpoint has answered, from 1.
  seq,

  /// A part of the request: `request.method`, `request.path`,
  /// `request.pathParams.<name>`, `request.query.<name>`,
  /// `request.headers.<name>`, `request.body` or `request.body.<path>`.
  request,

  /// A mock state value: `{{state.<key>}}`.
  state,

  /// A value of `fake:` in dev_mocks.yaml: `{{fake.<key>}}`.
  fake,
}

/// The parts of the request a `{{request.…}}` helper can read.
enum DevMockRequestField {
  /// The HTTP method, upper case.
  method,

  /// The path, without the query.
  path,

  /// One path parameter: `request.pathParams.id`.
  pathParams,

  /// One query parameter: `request.query.page`.
  query,

  /// One header, any case: `request.headers.x-request-id`.
  headers,

  /// The decoded body, or a path into it: `request.body.items[0].id`.
  body,
}

/// Thrown by [DevMockTemplate.parse] for a template that cannot be read.
final class DevMockTemplateException implements Exception {
  /// An error in [source] at [offset].
  const DevMockTemplateException(this.message, this.source, this.offset);

  /// What is wrong and how to fix it.
  final String message;

  /// The whole template.
  final String source;

  /// Where in [source] the error is.
  final int offset;

  @override
  String toString() => 'DevMockTemplateException: $message (at $offset)';
}

/// A piece of a parsed template.
sealed class DevMockTemplateNode {
  const DevMockTemplateNode();
}

/// Literal text, copied as it is.
final class DevMockTextNode extends DevMockTemplateNode {
  /// The text [text].
  const DevMockTextNode(this.text);

  /// The literal text, escapes resolved (`\{{` is `{{`).
  final String text;

  @override
  String toString() => 'Text(${jsonEncode(text)})';
}

/// One `{{…}}` tag: a [helper] with its [field], [key] and [args].
final class DevMockHelperNode extends DevMockTemplateNode {
  /// A tag calling [helper].
  const DevMockHelperNode({
    required this.helper,
    required this.source,
    required this.offset,
    this.field,
    this.key,
    this.args = const {},
    this.asJson = false,
  });

  /// What the tag computes.
  final DevMockHelper helper;

  /// For [DevMockHelper.request]: which part of the request.
  final DevMockRequestField? field;

  /// The name read: a header, query or path parameter, a body path
  /// (`a.b[0]`, empty for the whole body), a state or fake key.
  final String? key;

  /// Named arguments as written (`plus=5m` is `{'plus': '5m'}`).
  final Map<String, String> args;

  /// Whether the tag starts with `json`: the value keeps its JSON type when
  /// the tag is a whole JSON string value, and is JSON-encoded inside text.
  final bool asJson;

  /// The text between the braces, trimmed.
  final String source;

  /// Where the tag starts in the template.
  final int offset;

  /// [key] as a body path, for `request.body.<path>`.
  DevMockJsonPath? get bodyPath =>
      field == DevMockRequestField.body && key != null && key!.isNotEmpty
      ? DevMockJsonPath.parse(key!)
      : null;

  /// For `now`: `plus` minus `minus`.
  Duration get nowOffset =>
      (DevMockDurations.tryParse(args['plus']) ?? Duration.zero) -
      (DevMockDurations.tryParse(args['minus']) ?? Duration.zero);

  @override
  String toString() => 'Helper({{$source}})';
}

/// The values a template reads from, for one request.
final class DevMockTemplateContext {
  /// The values of one request.
  const DevMockTemplateContext({
    required this.now,
    required this.random,
    this.method = 'GET',
    this.path = '/',
    this.pathParams = const {},
    this.query = const {},
    this.headers = const {},
    this.body,
    this.state = const {},
    this.fake = const {},
    this.seq = 1,
  });

  /// The time `{{now}}` starts from.
  final DateTime now;

  /// Where `{{uuid}}` and `{{randomInt}}` come from.
  final Random random;

  /// The request method, upper case.
  final String method;

  /// The request path, without the query.
  final String path;

  /// Path parameters.
  final Map<String, String> pathParams;

  /// Query parameters: the first value, or a list when repeated.
  final Map<String, Object?> query;

  /// Headers, lower-case names.
  final Map<String, String> headers;

  /// The decoded request body (or its text when not decodable).
  final Object? body;

  /// Mock state.
  final Map<String, Object?> state;

  /// `fake:` values of dev_mocks.yaml.
  final Map<String, String> fake;

  /// The endpoint's call count.
  final int seq;
}

/// A parsed mock template: a small, safe Handlebars-like subset with no
/// code execution. Parse once, render per request.
///
/// ```dart
/// final template = DevMockTemplate.parse('Order {{request.pathParams.id}}');
/// template.render(context); // 'Order 42'
/// ```
///
/// [nodes] is the syntax tree; exporters walk it to translate helpers.
final class DevMockTemplate {
  DevMockTemplate._(this.source, List<DevMockTemplateNode> nodes)
    : nodes = List.unmodifiable(nodes);

  /// The names `now format=` accepts.
  static const Set<String> nowFormats = {'iso', 'epochMillis', 'epochSeconds'};

  /// The most values `{{randomInt}}` can pick from: `max - min` must be
  /// under it (the range of `Random.nextInt`).
  static const int randomIntMaxSpan = 0x100000000;

  /// Parses [source]; throws a [DevMockTemplateException] for an unclosed
  /// tag, an unknown helper, or a wrong argument.
  factory DevMockTemplate.parse(String source) =>
      DevMockTemplate._(source, _DevMockTemplateParser(source).parse());

  /// Whether [text] has a `{{` tag at all: cheap check before [parse].
  static bool hasTags(String text) => text.contains('{{');

  /// The template as written.
  final String source;

  /// Text and helper nodes, in order.
  final List<DevMockTemplateNode> nodes;

  /// The helper tags of [nodes].
  Iterable<DevMockHelperNode> get helpers =>
      nodes.whereType<DevMockHelperNode>();

  /// Whether the template has no helper: it renders as its text.
  bool get isLiteral => nodes.every((node) => node is DevMockTextNode);

  /// Whether the template is one `{{json …}}` tag and nothing else: as a
  /// whole JSON string value it renders to a typed value.
  bool get isTypedValue =>
      nodes.length == 1 &&
      nodes.single is DevMockHelperNode &&
      (nodes.single as DevMockHelperNode).asJson;

  /// The template rendered as text.
  String render(DevMockTemplateContext context) {
    if (nodes.length == 1 && nodes.single is DevMockTextNode) {
      return (nodes.single as DevMockTextNode).text;
    }
    final buffer = StringBuffer();
    for (final node in nodes) {
      switch (node) {
        case DevMockTextNode(:final text):
          buffer.write(text);
        case final DevMockHelperNode helper:
          buffer.write(_asText(evaluate(helper, context), helper.asJson));
      }
    }
    return buffer.toString();
  }

  /// The template rendered as a JSON value: typed when [isTypedValue],
  /// text otherwise.
  Object? renderValue(DevMockTemplateContext context) => isTypedValue
      ? evaluate(nodes.single as DevMockHelperNode, context)
      : render(context);

  /// What [node] computes for [context], typed: an int for `seq`, a map for
  /// `request.body`, a string for `now` in ISO format.
  static Object? evaluate(
    DevMockHelperNode node,
    DevMockTemplateContext context,
  ) {
    switch (node.helper) {
      case DevMockHelper.now:
        final time = context.now.toUtc().add(node.nowOffset);
        return switch (node.args['format'] ?? 'iso') {
          'epochMillis' => time.millisecondsSinceEpoch,
          'epochSeconds' => time.millisecondsSinceEpoch ~/ 1000,
          _ => time.toIso8601String(),
        };
      case DevMockHelper.uuid:
        return _uuid(context.random);
      case DevMockHelper.randomInt:
        final min = int.tryParse(node.args['min'] ?? '0') ?? 0;
        final max = int.tryParse(node.args['max'] ?? '100') ?? min;
        // Checked when parsed (see randomIntMaxSpan); still never throws.
        final span = max - min + 1;
        if (span <= 0 || span > randomIntMaxSpan) return min;
        return min + context.random.nextInt(span);
      case DevMockHelper.seq:
        return context.seq;
      case DevMockHelper.state:
        return context.state[node.key];
      case DevMockHelper.fake:
        return context.fake[node.key];
      case DevMockHelper.request:
        return switch (node.field!) {
          DevMockRequestField.method => context.method,
          DevMockRequestField.path => context.path,
          DevMockRequestField.pathParams => context.pathParams[node.key],
          DevMockRequestField.query => context.query[node.key],
          DevMockRequestField.headers =>
            context.headers[node.key!.toLowerCase()],
          DevMockRequestField.body => switch (node.bodyPath) {
            null => context.body,
            final path => path.find(context.body).value,
          },
        };
    }
  }

  static String _asText(Object? value, bool asJson) {
    if (asJson) return jsonEncode(value);
    return switch (value) {
      null => '',
      final String text => text,
      Map() || List() => jsonEncode(value),
      _ => '$value',
    };
  }

  static String _uuid(Random random) {
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0'));
    final text = hex.join();
    return '${text.substring(0, 8)}-${text.substring(8, 12)}-'
        '${text.substring(12, 16)}-${text.substring(16, 20)}-'
        '${text.substring(20)}';
  }

  @override
  String toString() => 'DevMockTemplate($source)';
}

/// Reads a template left to right into [DevMockTemplateNode]s.
final class _DevMockTemplateParser {
  _DevMockTemplateParser(this.source);

  final String source;

  static final RegExp _keyPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  List<DevMockTemplateNode> parse() {
    final nodes = <DevMockTemplateNode>[];
    final text = StringBuffer();
    var index = 0;
    while (index < source.length) {
      if (source.startsWith(r'\{{', index)) {
        text.write('{{');
        index += 3;
      } else if (source.startsWith('{{', index)) {
        final close = source.indexOf('}}', index + 2);
        if (close < 0) {
          throw DevMockTemplateException(
            'A "{{" is never closed. Close it with "}}", or write "\\{{" '
            'for literal braces.',
            source,
            index,
          );
        }
        if (text.isNotEmpty) {
          nodes.add(DevMockTextNode(text.toString()));
          text.clear();
        }
        nodes.add(_tag(source.substring(index + 2, close).trim(), index));
        index = close + 2;
      } else {
        text.write(source[index]);
        index++;
      }
    }
    if (text.isNotEmpty || nodes.isEmpty) {
      nodes.add(DevMockTextNode(text.toString()));
    }
    return nodes;
  }

  DevMockHelperNode _tag(String inner, int offset) {
    Never fail(String message) =>
        throw DevMockTemplateException('{{$inner}}: $message', source, offset);

    final tokens = _tokens(inner, fail);
    if (tokens.isEmpty) fail('empty tag. Write a helper, e.g. {{uuid}}.');
    var asJson = false;
    if (tokens.first == 'json') {
      asJson = true;
      tokens.removeAt(0);
      if (tokens.isEmpty) fail('"json" needs a helper: {{json seq}}.');
    }
    final expression = tokens.removeAt(0);
    if (expression.contains('=')) {
      fail('a tag starts with a helper, not an argument.');
    }
    final args = <String, String>{};
    for (final token in tokens) {
      final equals = token.indexOf('=');
      if (equals <= 0) {
        fail('unexpected "$token". Arguments are name=value, e.g. plus=5m.');
      }
      final name = token.substring(0, equals);
      var value = token.substring(equals + 1);
      if (value.length >= 2 &&
          (value[0] == '"' || value[0] == "'") &&
          value[value.length - 1] == value[0]) {
        value = value.substring(1, value.length - 1);
      }
      if (args.containsKey(name)) fail('argument "$name" is given twice.');
      args[name] = value;
    }

    final dot = expression.indexOf('.');
    final root = dot < 0 ? expression : expression.substring(0, dot);
    final rest = dot < 0 ? null : expression.substring(dot + 1);
    final helper = DevMockHelper.values
        .where((value) => value.name == root)
        .firstOrNull;
    if (helper == null) {
      fail(
        'unknown helper "$root". Use one of: '
        '${DevMockHelper.values.map((value) => value.name).join(', ')}.',
      );
    }

    void allowArgs(Set<String> allowed) {
      for (final name in args.keys) {
        if (!allowed.contains(name)) {
          fail(
            allowed.isEmpty
                ? '"$root" takes no arguments; remove "$name=".'
                : 'unknown argument "$name" for "$root". '
                      'Use: ${allowed.join(', ')}.',
          );
        }
      }
    }

    DevMockRequestField? field;
    String? key;
    switch (helper) {
      case DevMockHelper.now:
      case DevMockHelper.uuid:
      case DevMockHelper.randomInt:
      case DevMockHelper.seq:
        if (rest != null) fail('"$root" has no fields; remove ".$rest".');
        if (helper == DevMockHelper.now) {
          allowArgs(const {'plus', 'minus', 'format'});
          for (final name in const ['plus', 'minus']) {
            final value = args[name];
            if (value != null && DevMockDurations.tryParse(value) == null) {
              fail('$name=$value is not a duration. Write e.g. 5m, 2h, 1d.');
            }
          }
          final format = args['format'];
          if (format != null && !DevMockTemplate.nowFormats.contains(format)) {
            fail(
              'format=$format is unknown. '
              'Use ${DevMockTemplate.nowFormats.join(', ')}.',
            );
          }
        } else if (helper == DevMockHelper.randomInt) {
          allowArgs(const {'min', 'max'});
          final min = int.tryParse(args['min'] ?? '0');
          final max = int.tryParse(args['max'] ?? '100');
          if (min == null || max == null) {
            fail('min and max must be whole numbers, e.g. min=1 max=9.');
          }
          if (min > max) fail('min ($min) is greater than max ($max).');
          if (BigInt.from(max) - BigInt.from(min) >=
              BigInt.from(DevMockTemplate.randomIntMaxSpan)) {
            fail(
              'max - min must be under ${DevMockTemplate.randomIntMaxSpan} '
              '(min=$min max=$max).',
            );
          }
        } else {
          allowArgs(const {});
        }
      case DevMockHelper.state:
      case DevMockHelper.fake:
        allowArgs(const {});
        if (rest == null || !_keyPattern.hasMatch(rest)) {
          fail('write the key: {{$root.<key>}}, e.g. {{$root.phone}}.');
        }
        key = rest;
      case DevMockHelper.request:
        allowArgs(const {});
        if (rest == null) {
          fail(
            'write the part: request.method, request.path, '
            'request.pathParams.<name>, request.query.<name>, '
            'request.headers.<name> or request.body[.<path>].',
          );
        }
        final fieldDot = rest.indexOf('.');
        final fieldName = fieldDot < 0 ? rest : rest.substring(0, fieldDot);
        key = fieldDot < 0 ? null : rest.substring(fieldDot + 1);
        field = DevMockRequestField.values
            .where((value) => value.name == fieldName)
            .firstOrNull;
        if (field == null) {
          fail(
            'unknown request part "$fieldName". Use one of: '
            '${DevMockRequestField.values.map((value) => value.name).join(', ')}.',
          );
        }
        switch (field) {
          case DevMockRequestField.method:
          case DevMockRequestField.path:
            if (key != null) fail('request.$fieldName has no fields.');
          case DevMockRequestField.pathParams:
          case DevMockRequestField.query:
          case DevMockRequestField.headers:
            if (key == null || key.isEmpty) {
              fail('write the name: request.$fieldName.<name>.');
            }
          case DevMockRequestField.body:
            if (key != null) {
              try {
                DevMockJsonPath.parse(key);
              } on FormatException catch (error) {
                fail('bad body path: ${error.message}.');
              }
            }
        }
    }

    return DevMockHelperNode(
      helper: helper,
      field: field,
      key: key,
      args: Map.unmodifiable(args),
      asJson: asJson,
      source: inner,
      offset: offset,
    );
  }

  /// [inner] split at spaces outside quotes.
  static List<String> _tokens(String inner, Never Function(String) fail) {
    final tokens = <String>[];
    final token = StringBuffer();
    String? quote;
    for (var index = 0; index < inner.length; index++) {
      final character = inner[index];
      if (quote != null) {
        token.write(character);
        if (character == quote) quote = null;
      } else if (character == '"' || character == "'") {
        quote = character;
        token.write(character);
      } else if (character.trim().isEmpty) {
        if (token.isNotEmpty) {
          tokens.add(token.toString());
          token.clear();
        }
      } else {
        token.write(character);
      }
    }
    if (quote != null) fail('a quote ($quote) is never closed.');
    if (token.isNotEmpty) tokens.add(token.toString());
    return tokens;
  }
}
