import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/mock/core/dev_mock_yaml.dart';
import 'package:meta/meta.dart' show internal;

/// One segment of an endpoint path: literal text, or a `{name}` parameter.
final class DevMockPathSegment {
  /// A literal segment.
  const DevMockPathSegment.literal(this.text) : isParam = false;

  /// A `{name}` parameter; [text] is its name.
  const DevMockPathSegment.param(this.text) : isParam = true;

  /// The literal text, or the parameter's name.
  final String text;

  /// Whether this is a `{name}` parameter.
  final bool isParam;

  @override
  String toString() => isParam ? '{$text}' : text;
}

/// Which requests an endpoint answers: methods and a path.
final class DevMockRoute {
  /// Requests with one of [methods] (`ANY` for every method) to [path] (with
  /// `{name}` parameters) or, instead, whose whole path matches
  /// [pathPattern].
  DevMockRoute({required List<String> methods, this.path, this.pathPattern})
    : methods = List.unmodifiable(methods.map((m) => m.toUpperCase())),
      assert(
        (path == null) != (pathPattern == null),
        'Give exactly one of path and pathPattern',
      );

  /// What `method: ANY` is.
  static const String anyMethod = 'ANY';

  /// Upper-case methods; [anyMethod] matches every method.
  final List<String> methods;

  /// The path, with `{name}` parameters; null when [pathPattern] is used.
  final String? path;

  /// A regular expression the whole path must match; named groups
  /// (`(?<id>\d+)`) become path parameters.
  final String? pathPattern;

  /// Whether the route answers every method.
  bool get isAnyMethod => methods.contains(anyMethod);

  /// Whether the route answers [method] (any case).
  bool allowsMethod(String method) =>
      isAnyMethod || methods.contains(method.toUpperCase());

  /// The segments of [path]; empty for a [pathPattern] route. The root path
  /// `/` has no segment.
  @internal
  late final List<DevMockPathSegment> segments = path == null
      ? const []
      : List.unmodifiable(splitPath(path!).map(parseSegment));

  /// What the router tells paths apart by: the decoded segments, with every
  /// parameter alike (`/a/{id}` and `/a/{key}` answer the same calls). Null
  /// for a [pathPattern] route.
  @internal
  late final String? shape = path == null
      ? null
      : segments
            .map((s) => s.isParam ? '{}' : decodeSegment(s.text))
            .join('\u0000');

  /// Whether some method is answered by both this route and [other].
  @internal
  bool sharesMethod(DevMockRoute other) =>
      isAnyMethod || other.isAnyMethod || methods.any(other.methods.contains);

  /// [segment] percent-decoded; as it is when it cannot be.
  @internal
  static String decodeSegment(String segment) {
    if (!segment.contains('%')) return segment;
    try {
      return Uri.decodeComponent(segment);
    } on ArgumentError {
      return segment;
    } on FormatException {
      return segment;
    }
  }

  /// The names of the `{name}` parameters of [path], or of the named groups
  /// of [pathPattern].
  late final List<String> paramNames = path != null
      ? [
          for (final segment in segments)
            if (segment.isParam) segment.text,
        ]
      : RegExp(r'\(\?<([A-Za-z][A-Za-z0-9_]*)>')
            .allMatches(pathPattern!)
            .map((match) => match.group(1)!)
            .toList(growable: false);

  /// Whether [path] has no parameter.
  bool get isExact => path != null && segments.every((s) => !s.isParam);

  /// [pathPattern] compiled to match a whole path.
  late final RegExp? pattern = pathPattern == null
      ? null
      : RegExp('^(?:$pathPattern)\$');

  /// The non-empty segments of [path] (`/a//b/` is `[a, b]`).
  static List<String> splitPath(String path) =>
      path.split('/').where((part) => part.isNotEmpty).toList();

  /// [segment] read as a literal or a `{name}` parameter.
  @internal
  static DevMockPathSegment parseSegment(String segment) =>
      segment.length > 2 && segment.startsWith('{') && segment.endsWith('}')
      ? DevMockPathSegment.param(segment.substring(1, segment.length - 1))
      : DevMockPathSegment.literal(segment);

  /// The route as written in a mock file.
  Map<String, Object?> toJson() => {
    'method': methods.length == 1 ? methods.single : methods,
    if (path != null) 'path': path,
    if (pathPattern != null) 'pathPattern': pathPattern,
  };

  @override
  String toString() => '${methods.join('|')} ${path ?? '~$pathPattern'}';
}

/// How an endpoint picks among its responses.
enum DevMockResponseOrder {
  /// The first response whose `when` holds (default).
  firstMatch('first-match'),

  /// The n-th call gets the n-th response; the last one repeats. For
  /// polling flows (`pending`, `pending`, `done`). Responses have no `when`.
  sequence('sequence');

  const DevMockResponseOrder(this.yamlName);

  /// The value in a mock file.
  final String yamlName;

  /// The order named [name] in a mock file, or null.
  static DevMockResponseOrder? byName(String name) =>
      values.where((order) => order.yamlName == name).firstOrNull;
}

/// One mocked API endpoint: a [request] route and its [responses]. One per
/// file under `endpoints/`.
final class DevMockEndpoint {
  /// An endpoint [id] read from [file].
  DevMockEndpoint({
    required this.id,
    required this.request,
    required List<DevMockResponse> responses,
    this.file = '',
    this.description,
    this.responseOrder = DevMockResponseOrder.firstMatch,
    this.stateKey,
    this.initialState,
  }) : responses = List.unmodifiable(responses);

  /// Unique in the set (`auth.otp_request`); defaults to the file path under
  /// `endpoints/` with dots (`endpoints/auth/otp_request.yaml` is
  /// `auth.otp_request`).
  final String id;

  /// The file it was read from, relative to the mocks root; empty when
  /// built in code. Not written by [toJson].
  final String file;

  /// A note for people reading the mocks.
  final String? description;

  /// Which requests it answers.
  final DevMockRoute request;

  /// How it picks a response.
  final DevMockResponseOrder responseOrder;

  /// The state key this endpoint owns (`state: otp`): the target of a bare
  /// `setState: increment`.
  final String? stateKey;

  /// The value [stateKey] starts at; null for 0.
  final Object? initialState;

  /// Its responses, in file order; at least one.
  final List<DevMockResponse> responses;

  /// The response named [name], or null.
  DevMockResponse? response(String name) =>
      responses.where((response) => response.name == name).firstOrNull;

  /// The names a scenario's `force:` or `forceResponse` may use for this
  /// endpoint: [id], and `METHOD /path` for each method (`GET /v1/products`).
  Set<String> get keys => {
    id,
    if (request.path != null)
      for (final method in request.methods) '$method ${request.path}',
    if (request.pathPattern != null)
      for (final method in request.methods) '$method ${request.pathPattern}',
  };

  /// The endpoint as written in a mock file.
  Map<String, Object?> toJson() => {
    'id': id,
    if (description != null) 'description': description,
    'request': request.toJson(),
    if (responseOrder != DevMockResponseOrder.firstMatch)
      'response_order': responseOrder.yamlName,
    if (stateKey != null) 'state': stateKey,
    if (initialState != null) 'initialState': initialState,
    'responses': [for (final response in responses) response.toJson()],
  };

  /// The endpoint as a YAML file.
  String toYaml() => DevMockYaml.encode(toJson());

  @override
  String toString() => 'DevMockEndpoint($id: $request)';
}
