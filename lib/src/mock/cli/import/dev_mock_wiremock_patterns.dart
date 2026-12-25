import 'dart:convert';

import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_templates.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';

/// Checks by the name of the value they read.
typedef DevMockConditionMap = Map<String, List<DevMockMatcher>>;

/// Translates WireMock request patterns (`{"equalTo": "x"}`,
/// `matchesJsonPath`, `equalToJson`…) and Java regular expressions to
/// `when` checks. What has no exact form gives null.
abstract final class DevMockWireMockPatterns {
  /// Options of a pattern that are not patterns themselves.
  static const Set<String> _options = {
    'caseInsensitive', 'ignoreArrayOrder', 'ignoreExtraElements', //
  };

  /// [pattern] as checks of one value, or null when a part has no `when`
  /// form.
  ///
  /// WireMock's negative patterns need the value to be there while the
  /// mocks' accept a missing one, so they get `present: true` too, unless
  /// [isText] (a body as text is always there).
  static List<DevMockMatcher>? matchers(
    Map<Object?, Object?> pattern, {
    bool isText = false,
  }) {
    final result = <DevMockMatcher>[];
    var isEmpty = true;
    for (final entry in pattern.entries) {
      final name = '${entry.key}';
      if (_options.contains(name)) continue;
      isEmpty = false;
      final checks = _single(
        name,
        entry.value,
        ignoreCase: pattern['caseInsensitive'] == true,
        isText: isText,
      );
      if (checks == null || !merge(result, checks)) return null;
    }
    return isEmpty ? null : result;
  }

  static List<DevMockMatcher>? _single(
    String name,
    Object? value, {
    required bool ignoreCase,
    required bool isText,
  }) {
    List<DevMockMatcher> negative(DevMockMatchOp op, Object? expected) => [
      DevMockMatcher(op, expected),
      if (!isText) DevMockMatcher(DevMockMatchOp.present, true),
    ];

    switch (name) {
      case 'equalTo':
        if (value is Map || value is List) return null;
        if (!ignoreCase) return [DevMockMatcher(DevMockMatchOp.equals, value)];
        final regex = regExp('(?i)${_quote('$value')}');
        return regex == null
            ? null
            : [DevMockMatcher(DevMockMatchOp.matches, '^(?:$regex)\$')];
      case 'contains':
        return [DevMockMatcher(DevMockMatchOp.contains, '$value')];
      case 'doesNotContain':
        return negative(DevMockMatchOp.notMatches, _quote('$value'));
      case 'matches':
        if (value == '.*' && !isText) {
          return [DevMockMatcher(DevMockMatchOp.present, true)];
        }
        final regex = regExp('$value');
        return regex == null
            ? null
            : [DevMockMatcher(DevMockMatchOp.matches, '^(?:$regex)\$')];
      case 'doesNotMatch':
        final regex = regExp('$value');
        return regex == null
            ? null
            : negative(DevMockMatchOp.notMatches, '^(?:$regex)\$');
      case 'absent':
        // A body as text is always there: absent is empty.
        if (isText) {
          return [
            DevMockMatcher(
              value == true
                  ? DevMockMatchOp.matches
                  : DevMockMatchOp.notMatches,
              r'^$',
            ),
          ];
        }
        return [DevMockMatcher(DevMockMatchOp.present, value != true)];
      case 'equalToJson':
        final (:isValid, value: expected) = decodeJson(value);
        if (!isValid || isText || _hasPlaceholder(expected)) return null;
        return [DevMockMatcher(DevMockMatchOp.equals, expected)];
      case 'and':
        if (value is! List || value.isEmpty) return null;
        final all = <DevMockMatcher>[];
        for (final item in value) {
          final checks = item is Map ? matchers(item, isText: isText) : null;
          if (checks == null || !merge(all, checks)) return null;
        }
        return all;
      case 'or':
        return value is List ? _or(value) : null;
      case 'not':
        return value is Map ? _not(value, negative) : null;
      default:
        return null;
    }
  }

  /// `or` of texts is `oneOf`; `or` of absent and a negative pattern is
  /// the negative check alone, which accepts a missing value.
  static List<DevMockMatcher>? _or(List<Object?> items) {
    final options = <Object?>[];
    final others = <Map<Object?, Object?>>[];
    var absent = false;
    for (final item in items) {
      if (item is! Map || item.length != 1) return null;
      if (item['absent'] == true) {
        absent = true;
      } else if (item.containsKey('equalTo')) {
        options.add(item['equalTo']);
      } else {
        others.add(item);
      }
    }
    if (!absent && others.isEmpty && options.isNotEmpty) {
      return [DevMockMatcher(DevMockMatchOp.oneOf, options)];
    }
    if (absent && options.isEmpty && others.length == 1) {
      // Read as text, so no `present: true` is added.
      final checks = matchers(others.single, isText: true);
      if (checks != null &&
          checks.every((check) => check.op == DevMockMatchOp.notMatches)) {
        return checks;
      }
    }
    return null;
  }

  static List<DevMockMatcher>? _not(
    Map<Object?, Object?> pattern,
    List<DevMockMatcher> Function(DevMockMatchOp op, Object? expected) negative,
  ) {
    final checks = matchers(pattern);
    if (checks == null || checks.length != 1) return null;
    final check = checks.single;
    return switch (check.op) {
      DevMockMatchOp.equals => negative(
        DevMockMatchOp.notEquals,
        check.expected,
      ),
      DevMockMatchOp.contains => negative(
        DevMockMatchOp.notMatches,
        _quote('${check.expected}'),
      ),
      DevMockMatchOp.matches => negative(
        DevMockMatchOp.notMatches,
        check.expected,
      ),
      _ => null,
    };
  }

  /// Adds [checks] to [into]; false when they cannot be written together.
  ///
  /// A mock file holds each check once per value, so two different
  /// `contains` (or `matches`) become one `matches` that needs both.
  static bool merge(List<DevMockMatcher> into, List<DevMockMatcher> checks) {
    for (final check in checks) {
      final index = into.indexWhere((known) => known.op == check.op);
      if (index < 0) {
        into.add(check);
        continue;
      }
      final known = into[index];
      if (devMockLooseEquals(known.expected, check.expected)) continue;
      switch (check.op) {
        case DevMockMatchOp.matches:
          into[index] = DevMockMatcher(
            check.op,
            '${_lookahead('${known.expected}')}'
            '${_lookahead('${check.expected}')}',
          );
        case DevMockMatchOp.notMatches:
          into[index] = DevMockMatcher(
            check.op,
            '(?:${known.expected})|(?:${check.expected})',
          );
        case DevMockMatchOp.contains:
          into.removeAt(index);
          final both =
              '${_lookahead(_quote('${known.expected}'))}'
              '${_lookahead(_quote('${check.expected}'))}';
          if (!merge(into, [DevMockMatcher(DevMockMatchOp.matches, both)])) {
            return false;
          }
        default:
          return false;
      }
    }
    return true;
  }

  static String _lookahead(String regex) =>
      regex.startsWith('^(?=') ? regex : '^(?=[\\s\\S]*?(?:$regex))';

  /// The conditions on a JSON body of an `equalToJson` pattern's [value],
  /// or null when there is nothing to compare.
  static DevMockConditionMap? jsonConditions(Object? value) {
    final (:isValid, value: expected) = decodeJson(value);
    if (!isValid) return null;
    final result = <String, List<DevMockMatcher>>{};
    var isComplete = true;
    void walk(Object? node, String path) {
      switch (node) {
        case final Map<Object?, Object?> map when map.isNotEmpty:
          for (final entry in map.entries) {
            final key = _joinKey(path, '${entry.key}');
            if (key == null) {
              isComplete = false;
            } else {
              walk(entry.value, key);
            }
          }
        case final List<Object?> list
            when list.isNotEmpty && (path.isEmpty || _hasPlaceholder(list)):
          for (final (index, item) in list.indexed) {
            walk(item, '$path[$index]');
          }
        case _ when path.isEmpty:
          isComplete = false;
        case final String text when text.startsWith(r'${json-unit.'):
          final regex = text.startsWith(r'${json-unit.regex}')
              ? regExp(text.substring(r'${json-unit.regex}'.length))
              : null;
          result[path] = [
            regex == null
                ? DevMockMatcher(DevMockMatchOp.present, true)
                : DevMockMatcher(DevMockMatchOp.matches, '^(?:$regex)\$'),
          ];
        default:
          result[path] = [DevMockMatcher(DevMockMatchOp.equals, node)];
      }
    }

    walk(expected, '');
    return isComplete && result.isNotEmpty ? result : null;
  }

  static bool _hasPlaceholder(Object? value) => switch (value) {
    final String text => text.startsWith(r'${json-unit.'),
    final Map<Object?, Object?> map => map.values.any(_hasPlaceholder),
    final List<Object?> list => list.any(_hasPlaceholder),
    _ => false,
  };

  /// [value] decoded when it is JSON text; a JSON value as it is.
  static ({bool isValid, Object? value}) decodeJson(Object? value) {
    if (value is! String) return (isValid: true, value: value);
    try {
      return (isValid: true, value: jsonDecode(value));
    } on FormatException {
      return (isValid: false, value: null);
    }
  }

  /// The conditions of a `matchesJsonPath` pattern's [value]: a path, a
  /// `$[?(@.a == 'x' && @.b == 1)]` filter on the whole body, or
  /// `{expression: …, <pattern>}`.
  static DevMockConditionMap? jsonPathConditions(Object? value) {
    if (value is Map) {
      final key = bodyKey('${value['expression'] ?? ''}');
      if (key == null) return null;
      final pattern = {...value}..remove('expression');
      final checks = pattern.isEmpty
          ? [DevMockMatcher(DevMockMatchOp.present, true)]
          : matchers(pattern);
      return checks == null ? null : {key: checks};
    }
    final expression = '${value ?? ''}'.trim();
    final key = bodyKey(expression);
    if (key != null) {
      return {
        key: [DevMockMatcher(DevMockMatchOp.present, true)],
      };
    }
    final filter = RegExp(
      r'^\$(?:\.)?\[\?\s*\((.*)\)\s*\]$',
    ).firstMatch(expression)?.group(1);
    if (filter == null) return null;
    final result = <String, List<DevMockMatcher>>{};
    for (final term in filter.split('&&')) {
      final match = _filterTerm.firstMatch(term);
      final path = match == null ? null : bodyKey('\$${match.group(1)}');
      if (match == null || path == null) return null;
      final literal = match.group(3);
      final DevMockMatcher check;
      if (literal == null) {
        check = DevMockMatcher(DevMockMatchOp.present, true);
      } else {
        final (:isValid, value: expected) = literal.startsWith("'")
            ? (isValid: true, value: literal.substring(1, literal.length - 1))
            : decodeJson(literal);
        if (!isValid) return null;
        final op = switch (match.group(2)) {
          '==' => DevMockMatchOp.equals,
          '<' when expected is num => DevMockMatchOp.lessThan,
          '>' when expected is num => DevMockMatchOp.greaterThan,
          _ => null,
        };
        if (op == null) return null;
        check = DevMockMatcher(op, expected);
      }
      if (!merge(result.putIfAbsent(path, () => []), [check])) return null;
    }
    return result;
  }

  static final RegExp _filterTerm = RegExp(
    r'^\s*@((?:\.[A-Za-z0-9_\-]+|\[[^\]]+\])+)\s*'
    r'''(?:(==|<|>)\s*('[^'\\]*'|"[^"\\]*"|-?\d+(?:\.\d+)?|true|false|null))?\s*$''',
  );

  static final RegExp _pathPart = RegExp(
    r'''\.([A-Za-z0-9_\-]+)|\[(\d+)\]|\['([^'\]]+)'\]|\["([^"\]]+)"\]''',
  );

  /// The JSONPath [expression] (`$.a['b.c'][0]`) as a `when.body` key, or
  /// null when it is not a plain path to one value.
  static String? bodyKey(String expression) {
    final text = expression.trim();
    if (!text.startsWith(r'$') || text.length == 1) return null;
    String? key = '';
    var end = 1;
    while (end < text.length) {
      final part = _pathPart.matchAsPrefix(text, end);
      if (part == null) return null;
      final index = part.group(2);
      key = index != null
          ? '$key[$index]'
          : _joinKey(key!, part.group(1) ?? part.group(3) ?? part.group(4)!);
      if (key == null) return null;
      end = part.end;
    }
    return key;
  }

  /// [name] as a `when.body` key at the top of the body.
  static String? topKey(String name) => _joinKey('', name);

  static String? _joinKey(String path, String name) {
    if (RegExp(r'^[^.\[\]"\s]+$').hasMatch(name)) {
      return path.isEmpty ? name : '$path.$name';
    }
    if (name.isEmpty || name.contains(']') || name.contains('"')) return null;
    return '$path["$name"]';
  }

  static String _quote(String text) =>
      DevMockWireMockTemplates.quoteRegex(text);

  /// Java escapes that mean something else (or nothing) in Dart.
  static final RegExp _javaOnly = RegExp(
    r'\\[AzZGhHRXQEpPNae]|\\x\{|\[[^\]]*&&',
  );

  /// The Java regular expression [java] as a Dart one, or null when it has
  /// no equal. Leading `(?s)` and `(?i)` flags are written out.
  static String? regExp(String java) {
    var text = java;
    var dotAll = false;
    var ignoreCase = false;
    final flags = RegExp(r'^\(\?([a-zA-Z]+)\)').firstMatch(text);
    if (flags != null) {
      for (final flag in flags.group(1)!.split('')) {
        if (flag == 's') {
          dotAll = true;
        } else if (flag == 'i') {
          ignoreCase = true;
        } else {
          return null;
        }
      }
      text = text.substring(flags.end);
    }
    if (_javaOnly.hasMatch(text.replaceAll(r'\\', ''))) return null;
    if (ignoreCase && RegExp(r'\[|\\[xuck]|\(\?<').hasMatch(text)) return null;
    if (dotAll || ignoreCase) {
      final buffer = StringBuffer();
      var inClass = false;
      for (var index = 0; index < text.length; index++) {
        final character = text[index];
        if (character == r'\' && index + 1 < text.length) {
          buffer.write('$character${text[++index]}');
          continue;
        }
        if (character == '[') inClass = true;
        if (character == ']') inClass = false;
        final lower = character.toLowerCase();
        final upper = character.toUpperCase();
        if (dotAll && !inClass && character == '.') {
          buffer.write(r'[\s\S]');
        } else if (ignoreCase && lower != upper) {
          buffer.write('[$lower$upper]');
        } else {
          buffer.write(character);
        }
      }
      text = buffer.toString();
    }
    try {
      RegExp(text);
    } on FormatException {
      return null;
    }
    return text;
  }
}
