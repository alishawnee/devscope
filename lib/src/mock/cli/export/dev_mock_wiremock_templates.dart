import 'dart:convert';

import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:devscope/src/mock/core/dev_mock_template.dart';

/// What a template translation may know about the one WireMock stub it
/// is written for.
final class DevMockWireMockTemplateContext {
  /// A context for a stub of the endpoint [endpointId].
  DevMockWireMockTemplateContext({
    required this.endpointId,
    required this.responseName,
    required this.fake,
    required this.notes,
    this.hasPathTemplate = true,
    this.state = const {},
    this.initialState = const {},
    this.seq,
  });

  /// For notes.
  final String endpointId;

  /// For notes.
  final String responseName;

  /// `fake:` of dev_mocks.yaml, written as literals.
  final Map<String, String> fake;

  /// Where notes on what WireMock cannot do go.
  final List<String> notes;

  /// Whether the stub matches with `urlPathTemplate` (so
  /// `request.path.<name>` reads path parameters).
  final bool hasPathTemplate;

  /// State values known for this stub (after its `setState`), written as
  /// literals.
  final Map<String, Object?> state;

  /// Initial state values, written for state the stub cannot know.
  final Map<String, Object?> initialState;

  /// The call number, when the stub knows it (sequence stubs).
  final int? seq;

  void _note(String message) {
    final line = '$endpointId/$responseName: $message';
    if (!notes.contains(line)) notes.add(line);
  }
}

/// Translates mock templates to WireMock's Handlebars response templates
/// (`{{now offset='5 minutes'}}`, `{{randomValue type='UUID'}}`,
/// `{{jsonPath request.body '$.a'}}`…), and `when` matchers to WireMock
/// request patterns.
abstract final class DevMockWireMockTemplates {
  static const String _literalBrace = '@@DEV_LB@@';
  static const String _exprPrefix = '@@DEV_EXPR_';
  static const String _rawPrefix = '@@DEV_RAW_';

  /// Whether [text] holds a template tag.
  static bool hasTags(String text) => DevMockTemplate.hasTags(text);

  /// Whether [value] (JSON) holds a template tag in a string.
  static bool hasTagsIn(Object? value) => switch (value) {
    final String text => hasTags(text),
    final Map<Object?, Object?> map => map.values.any(hasTagsIn),
    final List<Object?> list => list.any(hasTagsIn),
    _ => false,
  };

  /// [text] (a whole template) as WireMock Handlebars text: helpers
  /// translated, literal `{{` escaped.
  static String text(String text, DevMockWireMockTemplateContext context) {
    final buffer = StringBuffer();
    for (final node in _parse(text, context)) {
      switch (node) {
        case DevMockTextNode(text: final literal):
          buffer.write(escapeLiteral(literal));
        case final DevMockHelperNode helper:
          final expression = _expression(helper, context);
          buffer.write(
            expression.handlebars ?? escapeLiteral(_asText(expression.value)),
          );
      }
    }
    return buffer.toString();
  }

  /// [value] (a JSON body) as WireMock Handlebars text: string leaves are
  /// translated; a whole `{{json …}}` value is written unquoted so it
  /// keeps its JSON type.
  static String json(Object? value, DevMockWireMockTemplateContext context) {
    final expressions = <String>[];
    String token(String prefix, String expression) {
      expressions.add(expression);
      return '$prefix${expressions.length - 1}@@';
    }

    Object? walk(Object? node) {
      switch (node) {
        case final Map<Object?, Object?> map:
          return {
            for (final entry in map.entries)
              '${entry.key}'.replaceAll('{{', _literalBrace): walk(entry.value),
          };
        case final List<Object?> list:
          return [for (final item in list) walk(item)];
        case final String text:
          if (!hasTags(text)) return text.replaceAll('{{', _literalBrace);
          final nodes = _parse(text, context);
          if (nodes.length == 1 &&
              nodes.single is DevMockHelperNode &&
              (nodes.single as DevMockHelperNode).asJson) {
            final expression = _expression(
              nodes.single as DevMockHelperNode,
              context,
            );
            final handlebars = expression.handlebars;
            if (handlebars == null) return walk(expression.value);
            if (expression.isTyped) return token(_rawPrefix, handlebars);
          }
          final buffer = StringBuffer();
          for (final part in nodes) {
            switch (part) {
              case DevMockTextNode(text: final literal):
                buffer.write(literal.replaceAll('{{', _literalBrace));
              case final DevMockHelperNode helper:
                final expression = _expression(helper, context);
                final handlebars = expression.handlebars;
                buffer.write(
                  handlebars == null
                      ? _asText(
                          expression.value,
                        ).replaceAll('{{', _literalBrace)
                      : token(_exprPrefix, handlebars),
                );
            }
          }
          return buffer.toString();
        default:
          return node;
      }
    }

    var encoded = jsonEncode(walk(value));
    for (var index = 0; index < expressions.length; index++) {
      encoded = encoded
          .replaceAll('"$_rawPrefix$index@@"', expressions[index])
          .replaceAll('$_exprPrefix$index@@', expressions[index]);
    }
    return encoded.replaceAll(_literalBrace, r'\{{');
  }

  /// [text] with `{{` escaped for Handlebars.
  static String escapeLiteral(String text) => text.replaceAll('{{', r'\{{');

  static List<DevMockTemplateNode> _parse(
    String text,
    DevMockWireMockTemplateContext context,
  ) {
    try {
      return DevMockTemplate.parse(text).nodes;
    } on DevMockTemplateException catch (error) {
      context._note(
        'a template cannot be read (${error.message}); written '
        'as text.',
      );
      return [DevMockTextNode(text)];
    }
  }

  static String _asText(Object? value) =>
      value is String ? value : jsonEncode(value);

  static _Expression _expression(
    DevMockHelperNode node,
    DevMockWireMockTemplateContext context,
  ) {
    switch (node.helper) {
      case DevMockHelper.now:
        final arguments = <String>[];
        final offset = node.nowOffset;
        if (offset != Duration.zero) {
          arguments.add("offset='${_offset(offset, context)}'");
        }
        final format = node.args['format'];
        if (format == 'epochMillis') arguments.add("format='epoch'");
        if (format == 'epochSeconds') arguments.add("format='unix'");
        final isNumber = format == 'epochMillis' || format == 'epochSeconds';
        return _Expression.handlebars(
          '{{now${arguments.map((a) => ' $a').join()}}}',
          isTyped: isNumber,
        );
      case DevMockHelper.uuid:
        return const _Expression.handlebars("{{randomValue type='UUID'}}");
      case DevMockHelper.randomInt:
        final min = int.tryParse(node.args['min'] ?? '') ?? 0;
        final max = int.tryParse(node.args['max'] ?? '') ?? 100;
        // WireMock's upper bound is exclusive; the mock's is inclusive.
        return _Expression.handlebars(
          '{{randomInt lower=$min upper=${max + 1}}}',
          isTyped: true,
        );
      case DevMockHelper.seq:
        final seq = context.seq;
        if (seq == null) {
          context._note(
            '{{seq}} (a call counter) has no WireMock helper; '
            'written as 1.',
          );
        }
        return _Expression.value(seq ?? 1);
      case DevMockHelper.state:
        final key = node.key ?? '';
        if (context.state.containsKey(key)) {
          return _Expression.value(context.state[key]);
        }
        context._note(
          '{{state.$key}} is only known in WireMock when the '
          'state is exported as a scenario; written as its initial value.',
        );
        return _Expression.value(context.initialState[key] ?? 0);
      case DevMockHelper.fake:
        return _Expression.value(context.fake[node.key ?? ''] ?? '');
      case DevMockHelper.request:
        return _request(node, context);
    }
  }

  static _Expression _request(
    DevMockHelperNode node,
    DevMockWireMockTemplateContext context,
  ) {
    final key = node.key ?? '';
    switch (node.field) {
      case DevMockRequestField.method:
        return const _Expression.handlebars('{{request.method}}');
      case DevMockRequestField.path || null:
        return const _Expression.handlebars('{{request.path}}');
      case DevMockRequestField.pathParams:
        if (!context.hasPathTemplate) {
          context._note(
            '{{request.pathParams.$key}} of a pathPattern route '
            'has no WireMock equivalent; written as the whole path.',
          );
          return const _Expression.handlebars('{{request.path}}');
        }
        return _Expression.handlebars('{{request.path.${_segment(key)}}}');
      case DevMockRequestField.query:
        return _Expression.handlebars('{{request.query.${_segment(key)}}}');
      case DevMockRequestField.headers:
        return _Expression.handlebars('{{request.headers.${_segment(key)}}}');
      case DevMockRequestField.body:
        final path = node.bodyPath;
        if (path == null) {
          return node.asJson
              ? const _Expression.handlebars(
                  '{{{request.body}}}',
                  isTyped: true,
                )
              : const _Expression.handlebars('{{request.body}}');
        }
        final expression = path.toJsonPath();
        final quote = expression.contains("'") ? '"' : "'";
        final call = 'jsonPath request.body $quote$expression$quote';
        if (node.asJson) {
          context._note(
            '{{json request.body.$key}} keeps numbers, bools, '
            'maps and lists; a text value is written without quotes.',
          );
          return _Expression.handlebars('{{{$call}}}', isTyped: true);
        }
        return _Expression.handlebars('{{$call}}');
    }
  }

  /// [key] as a Handlebars path segment: bare when simple, else `[key]`.
  static String _segment(String key) =>
      RegExp(r'^[A-Za-z0-9_\-]+$').hasMatch(key) ? key : '[$key]';

  static String _offset(
    Duration offset,
    DevMockWireMockTemplateContext context,
  ) {
    final sign = offset.isNegative ? '-' : '';
    var size = offset.abs();
    if (size.inMilliseconds % 1000 != 0) {
      context._note('a `now` offset below a second is rounded to seconds.');
      size = Duration(seconds: (size.inMilliseconds / 1000).round());
    }
    for (final (unit, length) in const [
      ('days', Duration(days: 1)),
      ('hours', Duration(hours: 1)),
      ('minutes', Duration(minutes: 1)),
    ]) {
      if (size.inSeconds % length.inSeconds == 0 && size.inSeconds > 0) {
        return '$sign${size.inSeconds ~/ length.inSeconds} $unit';
      }
    }
    return '$sign${size.inSeconds} seconds';
  }

  /// [matchers] as one WireMock string pattern (`{equalTo: …}`), `and`
  /// joined; null when one of them has no WireMock form (lessThan,
  /// greaterThan).
  ///
  /// With [orAbsent] (query parameters and headers), `notEquals` and
  /// `notMatches` become `{or: [{absent: true}, {doesNotMatch: …}]}`: the
  /// mocks accept a missing value there, while WireMock's `doesNotMatch`
  /// alone needs the value to be present.
  static Map<String, Object?>? pattern(
    List<DevMockMatcher> matchers, {
    bool orAbsent = false,
  }) {
    final patterns = <Map<String, Object?>>[];
    for (final matcher in matchers) {
      final pattern = _single(matcher);
      if (pattern == null) return null;
      final negative =
          matcher.op == DevMockMatchOp.notEquals ||
          matcher.op == DevMockMatchOp.notMatches;
      patterns.add(
        orAbsent && negative
            ? {
                'or': [
                  {'absent': true},
                  pattern,
                ],
              }
            : pattern,
      );
    }
    if (patterns.isEmpty) return null;
    return patterns.length == 1 ? patterns.single : {'and': patterns};
  }

  static Map<String, Object?>? _single(DevMockMatcher matcher) {
    final expected = matcher.expected;
    final text = expected is String ? expected : jsonEncode(expected);
    switch (matcher.op) {
      case DevMockMatchOp.equals:
        return {'equalTo': text};
      case DevMockMatchOp.notEquals:
        return {'doesNotMatch': quoteRegex(text)};
      case DevMockMatchOp.contains:
        return {'contains': text};
      case DevMockMatchOp.matches:
        return {'matches': '(?s).*(?:$text).*'};
      case DevMockMatchOp.notMatches:
        return {'doesNotMatch': '(?s).*(?:$text).*'};
      case DevMockMatchOp.present:
        return expected == true ? {'matches': '(?s).*'} : {'absent': true};
      case DevMockMatchOp.absent:
        return expected == true ? {'absent': true} : {'matches': '(?s).*'};
      case DevMockMatchOp.oneOf:
        if (expected is! List) return null;
        final options = [
          for (final option in expected) quoteRegex(_asText(option)),
        ];
        return {'matches': '(?:${options.join('|')})'};
      case DevMockMatchOp.lessThan:
      case DevMockMatchOp.greaterThan:
        return null;
    }
  }

  /// [text] as a regular expression matching exactly it.
  static String quoteRegex(String text) =>
      text.replaceAllMapped(RegExp(r'[\\^$.|?*+()\[\]{}]'), (m) => '\\${m[0]}');
}

/// A translated helper: a Handlebars expression, or a literal [value]
/// (fake and known state values, call numbers).
final class _Expression {
  const _Expression.handlebars(String this.handlebars, {this.isTyped = false})
    : value = null;

  const _Expression.value(this.value) : handlebars = null, isTyped = true;

  final String? handlebars;
  final Object? value;

  /// Whether a whole `{{json …}}` value renders as a JSON number, bool,
  /// map or list (written unquoted).
  final bool isTyped;
}
