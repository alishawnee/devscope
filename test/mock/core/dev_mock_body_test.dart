import 'package:devscope/src/mock/core/dev_mock_body.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('devMockJsonBody', () {
    test('should keep plain JSON as it is', () {
      final body = {
        'a': [1, 'b', null, true],
      };

      expect(identical(devMockJsonBody(body), body), isTrue);
      expect(devMockJsonBody('text'), 'text');
      expect(devMockJsonBody(null), isNull);
    });

    test('should turn models into their JSON, nested ones too', () {
      expect(devMockJsonBody(const _User(7)), {'id': 7});
      expect(
        devMockJsonBody({
          'users': const [_User(1)],
        }),
        {
          'users': [
            {'id': 1},
          ],
        },
      );
    });

    test('should never throw on what cannot be encoded', () {
      final body = {'at': DateTime.utc(2026)};

      expect(devMockJsonBody(Object()), isNull);
      expect(devMockJsonBody(const Stream<int>.empty()), isNull);
      expect(devMockJsonBody(body), same(body));
      expect(devMockJsonBody(const _Broken()), isNull);
    });
  });
}

class _User {
  const _User(this.id);

  final int id;

  Map<String, Object?> toJson() => {'id': id};
}

class _Broken {
  const _Broken();

  Map<String, Object?> toJson() => throw StateError('not ready');
}
