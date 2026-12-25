import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/core/dev_mock_router.dart';
import 'package:flutter_test/flutter_test.dart';

DevMockEndpoint endpoint(
  String id, {
  String? path,
  String? pattern,
  List<String> methods = const ['GET'],
}) => DevMockEndpoint(
  id: id,
  request: DevMockRoute(methods: methods, path: path, pathPattern: pattern),
  responses: [DevMockResponse(name: 'ok')],
);

List<String> ids(DevMockRouter router, String path) =>
    router.match(path).map((match) => match.endpoint.id).toList();

void main() {
  group('DevMockRouter', () {
    final router = DevMockRouter([
      endpoint('pattern', pattern: r'/v1/orders/(?<id>\d+)'),
      endpoint('param', path: '/v1/orders/{id}'),
      endpoint('exact', path: '/v1/orders/latest'),
      endpoint('nested', path: '/v1/orders/{orderId}/items/{itemId}'),
      endpoint('literal-first', path: '/v1/{kind}/latest/items/{itemId}'),
      endpoint('root', path: '/'),
    ]);

    test('should match a path written percent-encoded or not', () {
      // Arrange
      final encoded = DevMockRouter([
        endpoint('space', path: '/files/my%20file'),
        endpoint('arabic', path: '/files/%D9%85%D9%84%D9%81'),
        endpoint('plain', path: '/files/صورة'),
        endpoint('broken', path: '/files/100%'),
      ]);

      // Assert
      expect(ids(encoded, '/files/my%20file'), ['space']);
      expect(ids(encoded, '/files/my file'), ['space']);
      expect(ids(encoded, '/files/%D9%85%D9%84%D9%81'), ['arabic']);
      expect(ids(encoded, Uri.encodeFull('/files/صورة')), ['plain']);
      expect(ids(encoded, '/files/100%'), ['broken']);
    });

    test('should put exact paths before parameters before patterns', () {
      // Assert
      expect(ids(router, '/v1/orders/latest'), ['exact', 'param']);
      expect(ids(router, '/v1/orders/42'), ['param', 'pattern']);
      expect(ids(router, '/v1/orders/abc'), ['param']);
    });

    test('should prefer the leftmost literal segment to a parameter', () {
      // Assert: /v1/orders/{orderId}/… has a literal where
      // /v1/{kind}/latest/… has a parameter.
      expect(ids(router, '/v1/orders/latest/items/9'), [
        'nested',
        'literal-first',
      ]);
    });

    test('should capture and decode path parameters', () {
      // Act
      final match = router.match('/v1/orders/a%20b/items/7').single;

      // Assert
      expect(match.endpoint.id, 'nested');
      expect(match.pathParams, {'orderId': 'a b', 'itemId': '7'});
      expect(router.match('/v1/orders/42').last.pathParams, {'id': '42'});
    });

    test('should ignore trailing and doubled slashes, and match the root', () {
      // Assert
      expect(ids(router, '/v1/orders/latest/'), ['exact', 'param']);
      expect(ids(router, '//v1//orders/latest'), ['exact', 'param']);
      expect(ids(router, '/'), ['root']);
      expect(ids(router, '/v2/none'), isEmpty);
    });

    test('should match a pattern against the whole path only', () {
      // Assert
      expect(ids(router, '/v1/orders/42/extra'), isEmpty);
      expect(ids(router, '/x/v1/orders/42'), isEmpty);
    });

    test(
      'should find a path among many endpoints quickly',
      () {
        // Arrange
        final many = DevMockRouter([
          for (var i = 0; i < 20000; i++)
            endpoint('e$i', path: '/v1/resource$i/{id}/detail'),
        ]);
        final watch = Stopwatch()..start();

        // Act
        for (var i = 0; i < 2000; i++) {
          expect(
            many.match('/v1/resource${i * 7}/9/detail').single.endpoint.id,
            'e${i * 7}',
          );
        }

        // Assert: a linear scan would need 40 million path checks.
        expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
      },
      // Timed: a slow CI can retry it (dart_test.yaml).
      tags: ['perf'],
    );
  });
}
