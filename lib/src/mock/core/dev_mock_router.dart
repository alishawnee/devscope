import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';

/// An endpoint whose path matched, with the path parameters it captured.
final class DevMockRouteMatch {
  /// [endpoint] matched with [pathParams].
  const DevMockRouteMatch(this.endpoint, this.pathParams);

  /// The endpoint.
  final DevMockEndpoint endpoint;

  /// Captured `{name}` parameters or named groups, percent-decoded.
  final Map<String, String> pathParams;
}

/// Finds the endpoints whose path matches a request path, in priority
/// order: exact paths, then `{param}` paths (literal segments before
/// parameters, left to right), then `pathPattern`s in set order.
///
/// Paths live in a segment tree, so finding them costs the path's length,
/// not the number of endpoints; only `pathPattern`s are tried one by one.
final class DevMockRouter {
  /// An index of [endpoints], kept in their order.
  DevMockRouter(Iterable<DevMockEndpoint> endpoints) {
    for (final endpoint in endpoints) {
      final route = endpoint.request;
      if (route.path == null) {
        _patterns.add(endpoint);
        continue;
      }
      var node = _root;
      for (final segment in route.segments) {
        node = segment.isParam
            ? (node.param ??= _Node())
            // Decoded like the request's: `/my%20file` in a mock file is
            // the path a client sends.
            : node.literals.putIfAbsent(_decode(segment.text), _Node.new);
      }
      node.endpoints.add(endpoint);
    }
  }

  final _Node _root = _Node();
  final List<DevMockEndpoint> _patterns = [];

  /// The endpoints matching [path], best first, whatever their methods.
  List<DevMockRouteMatch> match(String path) {
    final segments = [
      for (final segment in DevMockRoute.splitPath(path)) _decode(segment),
    ];
    final matches = <DevMockRouteMatch>[];
    final leaves = <_Node>[];
    _walk(_root, segments, 0, leaves);
    // Exact paths first: a leaf reached with no parameter.
    for (final exactFirst in [true, false]) {
      for (final leaf in leaves) {
        for (final endpoint in leaf.endpoints) {
          if (endpoint.request.isExact != exactFirst) continue;
          matches.add(DevMockRouteMatch(endpoint, _params(endpoint, segments)));
        }
      }
    }
    final decodedPath = '/${segments.join('/')}';
    for (final endpoint in _patterns) {
      final pattern = endpoint.request.pattern!;
      final found =
          pattern.firstMatch(path) ??
          (decodedPath == path ? null : pattern.firstMatch(decodedPath));
      if (found == null) continue;
      matches.add(
        DevMockRouteMatch(endpoint, {
          for (final name in found.groupNames)
            if (found.namedGroup(name) case final String value) name: value,
        }),
      );
    }
    return matches;
  }

  static void _walk(
    _Node node,
    List<String> segments,
    int index,
    List<_Node> leaves,
  ) {
    if (index == segments.length) {
      if (node.endpoints.isNotEmpty) leaves.add(node);
      return;
    }
    final literal = node.literals[segments[index]];
    if (literal != null) _walk(literal, segments, index + 1, leaves);
    final param = node.param;
    if (param != null && segments[index].isNotEmpty) {
      _walk(param, segments, index + 1, leaves);
    }
  }

  static Map<String, String> _params(
    DevMockEndpoint endpoint,
    List<String> segments,
  ) {
    final routeSegments = endpoint.request.segments;
    return {
      for (var index = 0; index < routeSegments.length; index++)
        if (routeSegments[index].isParam)
          routeSegments[index].text: segments[index],
    };
  }

  static String _decode(String segment) => DevMockRoute.decodeSegment(segment);
}

final class _Node {
  final Map<String, _Node> literals = {};
  _Node? param;
  final List<DevMockEndpoint> endpoints = [];
}
