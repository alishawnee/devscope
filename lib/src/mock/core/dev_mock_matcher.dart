import 'package:devscope/src/mock/core/dev_mock_json_path.dart';
import 'package:meta/meta.dart' show internal;

/// What a [DevMockMatcher] checks, by its YAML name.
enum DevMockMatchOp {
  /// The value equals the expected one (`1` and `"1"` are equal).
  equals('equals'),

  /// The value is missing or differs from the expected one.
  notEquals('notEquals'),

  /// A string holds the expected text, a list the expected item, or a map
  /// the expected key.
  contains('contains'),

  /// The value, as text, matches the regular expression.
  matches('matches'),

  /// The value is missing or, as text, does not match the expression.
  notMatches('notMatches'),

  /// `present: true`: the value exists; `present: false`: it does not.
  present('present'),

  /// `absent: true`: the value does not exist; `absent: false`: it does.
  absent('absent'),

  /// The value equals one of the expected list's items.
  oneOf('oneOf'),

  /// The value is a number (or numeric text) below the expected number.
  lessThan('lessThan'),

  /// The value is a number (or numeric text) above the expected number.
  greaterThan('greaterThan');

  const DevMockMatchOp(this.yamlName);

  /// The key that names this check in a mock file.
  final String yamlName;

  /// The check named [name] in a mock file, or null.
  static DevMockMatchOp? byName(String name) {
    for (final op in values) {
      if (op.yamlName == name) return op;
    }
    return null;
  }
}

/// One check of one value: `{matches: '^964'}`, `{lessThan: 3}`, or a bare
/// scalar (an [DevMockMatchOp.equals]).
final class DevMockMatcher {
  /// A check of [op] against [expected].
  ///
  /// [expected] is what the file holds: text for [DevMockMatchOp.matches]
  /// (a valid regular expression), a bool for [DevMockMatchOp.present] and
  /// [DevMockMatchOp.absent], a list for [DevMockMatchOp.oneOf], a number for
  /// [DevMockMatchOp.lessThan] and [DevMockMatchOp.greaterThan].
  DevMockMatcher(this.op, this.expected);

  /// What is checked.
  final DevMockMatchOp op;

  /// The value checked against, as written in the file.
  final Object? expected;

  late final RegExp? _regExp =
      op == DevMockMatchOp.matches || op == DevMockMatchOp.notMatches
      ? RegExp('$expected')
      : null;

  /// Whether a value that was [found] as [actual] passes this check.
  bool test({required bool found, Object? actual}) {
    switch (op) {
      case DevMockMatchOp.present:
        return found == (expected == true);
      case DevMockMatchOp.absent:
        return found != (expected == true);
      case DevMockMatchOp.notEquals:
        return !found || !devMockLooseEquals(actual, expected);
      case DevMockMatchOp.notMatches:
        return !found || actual == null || !_regExp!.hasMatch(_text(actual));
      case DevMockMatchOp.equals:
        return found && devMockLooseEquals(actual, expected);
      case DevMockMatchOp.contains:
        if (!found) return false;
        if (actual is String) return actual.contains('$expected');
        if (actual is List) {
          return actual.any((item) => devMockLooseEquals(item, expected));
        }
        if (actual is Map) return actual.containsKey('$expected');
        return false;
      case DevMockMatchOp.matches:
        return found && actual != null && _regExp!.hasMatch(_text(actual));
      case DevMockMatchOp.oneOf:
        final options = expected;
        return found &&
            options is List &&
            options.any((option) => devMockLooseEquals(actual, option));
      case DevMockMatchOp.lessThan:
      case DevMockMatchOp.greaterThan:
        if (!found) return false;
        final left = _number(actual);
        final right = _number(expected);
        if (left == null || right == null) return false;
        return op == DevMockMatchOp.lessThan ? left < right : left > right;
    }
  }

  /// The check as written in YAML: `{matches: …}`.
  Map<String, Object?> toJson() => {op.yamlName: expected};

  @override
  String toString() => '${op.yamlName}: $expected';

  static String _text(Object actual) => actual is String ? actual : '$actual';

  static num? _number(Object? value) => switch (value) {
    final num number => number,
    final String text => num.tryParse(text.trim()),
    _ => null,
  };
}

/// Whether [actual] equals [expected] as mocks compare values: deep for maps
/// and lists, numbers by value, and a number or bool equal to its text
/// (`1 == "1"`, `true == "true"`), since query and header values are text.
@internal
bool devMockLooseEquals(Object? actual, Object? expected) {
  if (actual is num && expected is num) return actual == expected;
  if (actual is String && (expected is num || expected is bool)) {
    return actual == '$expected' ||
        (expected is num && num.tryParse(actual) == expected);
  }
  if (expected is String && (actual is num || actual is bool)) {
    return devMockLooseEquals(expected, actual);
  }
  if (actual is List && expected is List) {
    if (actual.length != expected.length) return false;
    for (var index = 0; index < actual.length; index++) {
      if (!devMockLooseEquals(actual[index], expected[index])) return false;
    }
    return true;
  }
  if (actual is Map && expected is Map) {
    if (actual.length != expected.length) return false;
    for (final entry in expected.entries) {
      if (!actual.containsKey(entry.key) ||
          !devMockLooseEquals(actual[entry.key], entry.value)) {
        return false;
      }
    }
    return true;
  }
  return actual == expected;
}

/// The checks on one named value: a query parameter, a header, a body path,
/// a path parameter or a state key. All [matchers] must pass.
final class DevMockCondition {
  /// Checks of the value named [key].
  DevMockCondition(this.key, List<DevMockMatcher> matchers)
    : matchers = List.unmodifiable(matchers);

  /// The name as written: a query or header name, a body path (`a.b[0]`), a
  /// path parameter or a state key.
  final String key;

  /// The checks; all must pass.
  final List<DevMockMatcher> matchers;

  /// [key] as a body path; only meaningful for `when.body`.
  @internal
  late final DevMockJsonPath bodyPath = DevMockJsonPath.parse(key);

  /// Whether every check passes for a value [found] as [actual].
  bool test({required bool found, Object? actual}) {
    for (final matcher in matchers) {
      if (!matcher.test(found: found, actual: actual)) return false;
    }
    return true;
  }

  /// The checks as written in YAML: a bare scalar for one `equals` of a
  /// scalar, otherwise a map of checks.
  Object? toJson() {
    if (matchers.length == 1 && matchers.single.op == DevMockMatchOp.equals) {
      final expected = matchers.single.expected;
      if (expected is! Map && expected is! List) return expected;
    }
    return {for (final matcher in matchers) ...matcher.toJson()};
  }

  @override
  String toString() => '$key ${matchers.join(', ')}';
}

/// What a request looks like to `when`: every value it can be matched on.
///
/// Header names are lower case; query values are the first value, or a
/// list when a parameter repeats.
final class DevMockWhenInput {
  /// The values of one request.
  const DevMockWhenInput({
    this.query = const {},
    this.headers = const {},
    this.body,
    this.hasBody = false,
    this.bodyText = '',
    this.pathParams = const {},
    this.state = const {},
  });

  /// Query parameters.
  final Map<String, Object?> query;

  /// Headers, lower-case names.
  final Map<String, String> headers;

  /// The decoded body (JSON or form fields), when [hasBody].
  final Object? body;

  /// Whether the body could be decoded into [body].
  final bool hasBody;

  /// The body as text.
  final String bodyText;

  /// Path parameters (`{id}` or named groups of a `pathPattern`).
  final Map<String, String> pathParams;

  /// The current mock state.
  final Map<String, Object?> state;
}

/// When a response is chosen: every condition must hold. Empty means always.
final class DevMockWhen {
  /// Conditions on each part of the request.
  DevMockWhen({
    List<DevMockCondition> query = const [],
    List<DevMockCondition> headers = const [],
    List<DevMockCondition> body = const [],
    List<DevMockMatcher> bodyText = const [],
    List<DevMockCondition> pathParams = const [],
    List<DevMockCondition> state = const [],
  }) : query = List.unmodifiable(query),
       headers = List.unmodifiable(headers),
       body = List.unmodifiable(body),
       bodyText = List.unmodifiable(bodyText),
       pathParams = List.unmodifiable(pathParams),
       state = List.unmodifiable(state);

  /// Always holds.
  static final DevMockWhen always = DevMockWhen();

  /// Conditions on query parameters.
  final List<DevMockCondition> query;

  /// Conditions on headers; names compare without case.
  final List<DevMockCondition> headers;

  /// Conditions on the decoded body, by path (`user.id`, `items[0].sku`).
  final List<DevMockCondition> body;

  /// Checks of the body as text.
  final List<DevMockMatcher> bodyText;

  /// Conditions on path parameters.
  final List<DevMockCondition> pathParams;

  /// Conditions on mock state keys.
  final List<DevMockCondition> state;

  /// Whether there is no condition.
  bool get isEmpty =>
      query.isEmpty &&
      headers.isEmpty &&
      body.isEmpty &&
      bodyText.isEmpty &&
      pathParams.isEmpty &&
      state.isEmpty;

  /// Whether every condition holds for [input].
  @internal
  bool test(DevMockWhenInput input) {
    for (final condition in query) {
      if (!_testIn(condition, input.query, condition.key)) return false;
    }
    for (final condition in headers) {
      if (!_testIn(condition, input.headers, condition.key.toLowerCase())) {
        return false;
      }
    }
    for (final condition in pathParams) {
      if (!_testIn(condition, input.pathParams, condition.key)) return false;
    }
    for (final condition in state) {
      if (!_testIn(condition, input.state, condition.key)) return false;
    }
    for (final condition in body) {
      final (:found, :value) = input.hasBody
          ? condition.bodyPath.find(input.body)
          : (found: false, value: null);
      if (!condition.test(found: found, actual: value)) return false;
    }
    for (final matcher in bodyText) {
      if (!matcher.test(found: true, actual: input.bodyText)) return false;
    }
    return true;
  }

  static bool _testIn(
    DevMockCondition condition,
    Map<String, Object?> values,
    String key,
  ) => condition.test(found: values.containsKey(key), actual: values[key]);

  /// The conditions as written in YAML, empty parts left out.
  Map<String, Object?> toJson() {
    Map<String, Object?> conditions(List<DevMockCondition> list) => {
      for (final condition in list) condition.key: condition.toJson(),
    };
    return {
      if (query.isNotEmpty) 'query': conditions(query),
      if (headers.isNotEmpty) 'headers': conditions(headers),
      if (body.isNotEmpty) 'body': conditions(body),
      if (bodyText.isNotEmpty)
        'bodyText': {for (final matcher in bodyText) ...matcher.toJson()},
      if (pathParams.isNotEmpty) 'pathParams': conditions(pathParams),
      if (state.isNotEmpty) 'state': conditions(state),
    };
  }
}
