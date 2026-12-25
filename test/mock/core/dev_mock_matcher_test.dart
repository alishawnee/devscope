import 'package:devscope/src/mock/core/dev_mock_json_path.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

bool check(
  DevMockMatchOp op,
  Object? expected, {
  bool found = true,
  Object? actual,
}) => DevMockMatcher(op, expected).test(found: found, actual: actual);

void main() {
  group('devMockLooseEquals', () {
    test('should treat text and numbers or bools as equal by value', () {
      // Assert
      expect(devMockLooseEquals('1', 1), isTrue);
      expect(devMockLooseEquals(1, '1'), isTrue);
      expect(devMockLooseEquals('1.50', 1.5), isTrue);
      expect(devMockLooseEquals('true', true), isTrue);
      expect(devMockLooseEquals(1, 1.0), isTrue);
      expect(devMockLooseEquals('1', 2), isFalse);
    });

    test('should compare maps and lists deeply', () {
      // Assert
      expect(
        devMockLooseEquals(
          {
            'a': 1,
            'b': [1, '2'],
          },
          {
            'b': ['1', 2],
            'a': '1',
          },
        ),
        isTrue,
      );
      expect(devMockLooseEquals({'a': 1}, {'a': 1, 'b': 2}), isFalse);
      expect(devMockLooseEquals([1, 2], [2, 1]), isFalse);
      expect(devMockLooseEquals([1, 2], ['1', 2]), isTrue);
      expect(devMockLooseEquals([1, 2, 3], [1, 2]), isFalse);
      expect(devMockLooseEquals([1], [1, 2]), isFalse);
    });
  });

  group('DevMockMatcher', () {
    test('should check equals and notEquals', () {
      // Assert
      expect(check(DevMockMatchOp.equals, 'ar', actual: 'ar'), isTrue);
      expect(check(DevMockMatchOp.equals, 'ar', found: false), isFalse);
      expect(check(DevMockMatchOp.notEquals, 'ar', actual: 'en'), isTrue);
      expect(check(DevMockMatchOp.notEquals, 'ar', found: false), isTrue);
      expect(check(DevMockMatchOp.notEquals, null, found: false), isTrue);
      expect(check(DevMockMatchOp.notEquals, 'ar', actual: 'ar'), isFalse);
    });

    test('should check contains on text, lists and maps', () {
      // Assert
      expect(check(DevMockMatchOp.contains, 'ell', actual: 'hello'), isTrue);
      expect(check(DevMockMatchOp.contains, 2, actual: ['1', '2']), isTrue);
      expect(check(DevMockMatchOp.contains, 'a', actual: {'a': 1}), isTrue);
      expect(check(DevMockMatchOp.contains, 'x', actual: 5), isFalse);
    });

    test('should check matches and notMatches as text', () {
      // Assert
      expect(check(DevMockMatchOp.matches, r'^\d+$', actual: 42), isTrue);
      expect(check(DevMockMatchOp.matches, r'^\d+$', actual: 'a'), isFalse);
      expect(check(DevMockMatchOp.matches, '.', found: false), isFalse);
      expect(check(DevMockMatchOp.notMatches, r'^\d+$', actual: 'a'), isTrue);
      expect(check(DevMockMatchOp.notMatches, '.', found: false), isTrue);
    });

    test('should check present and absent', () {
      // Assert
      expect(check(DevMockMatchOp.present, true, actual: null), isTrue);
      expect(check(DevMockMatchOp.present, true, found: false), isFalse);
      expect(check(DevMockMatchOp.present, false, found: false), isTrue);
      expect(check(DevMockMatchOp.absent, true, found: false), isTrue);
      expect(check(DevMockMatchOp.absent, true, actual: 'x'), isFalse);
    });

    test('should check oneOf, lessThan and greaterThan', () {
      // Assert
      expect(check(DevMockMatchOp.oneOf, ['0', '999'], actual: '999'), isTrue);
      expect(check(DevMockMatchOp.oneOf, ['0'], actual: '1'), isFalse);
      expect(check(DevMockMatchOp.lessThan, 3, actual: 2), isTrue);
      expect(check(DevMockMatchOp.lessThan, 3, actual: '2'), isTrue);
      expect(check(DevMockMatchOp.lessThan, 3, actual: 3), isFalse);
      expect(check(DevMockMatchOp.greaterThan, 2, actual: 3), isTrue);
      expect(check(DevMockMatchOp.greaterThan, 2, actual: 'many'), isFalse);
      expect(check(DevMockMatchOp.greaterThan, 2, found: false), isFalse);
    });
  });

  group('DevMockWhen', () {
    final when = DevMockWhen(
      query: [
        DevMockCondition('lang', [DevMockMatcher(DevMockMatchOp.equals, 'ar')]),
      ],
      headers: [
        DevMockCondition('Authorization', [
          DevMockMatcher(DevMockMatchOp.present, true),
        ]),
      ],
      body: [
        DevMockCondition('items[0].sku', [
          DevMockMatcher(DevMockMatchOp.equals, 'SKU-1'),
        ]),
      ],
      bodyText: [DevMockMatcher(DevMockMatchOp.contains, 'SKU')],
      pathParams: [
        DevMockCondition('id', [DevMockMatcher(DevMockMatchOp.equals, 7)]),
      ],
      state: [
        DevMockCondition('tries', [DevMockMatcher(DevMockMatchOp.lessThan, 3)]),
      ],
    );

    DevMockWhenInput input({
      String lang = 'ar',
      Map<String, String> headers = const {'authorization': 'Bearer x'},
      Object? body = const {
        'items': [
          {'sku': 'SKU-1'},
        ],
      },
      int tries = 0,
    }) => DevMockWhenInput(
      query: {'lang': lang},
      headers: headers,
      body: body,
      hasBody: body != null,
      bodyText: '$body',
      pathParams: const {'id': '7'},
      state: {'tries': tries},
    );

    test('should hold when every condition holds', () {
      // Assert
      expect(when.test(input()), isTrue);
      expect(when.isEmpty, isFalse);
      expect(DevMockWhen.always.test(const DevMockWhenInput()), isTrue);
    });

    test('should fail when any one condition fails', () {
      // Assert
      expect(when.test(input(lang: 'en')), isFalse);
      expect(when.test(input(headers: const {})), isFalse);
      expect(when.test(input(body: null)), isFalse);
      expect(
        when.test(
          input(
            body: const {
              'items': [
                {'sku': 'SKU-2'},
              ],
            },
          ),
        ),
        isFalse,
      );
      expect(when.test(input(tries: 3)), isFalse);
    });

    test('should write each condition back as in the file', () {
      // Assert
      expect(when.toJson(), {
        'query': {'lang': 'ar'},
        'headers': {
          'Authorization': {'present': true},
        },
        'body': {'items[0].sku': 'SKU-1'},
        'bodyText': {'contains': 'SKU'},
        'pathParams': {'id': 7},
        'state': {
          'tries': {'lessThan': 3},
        },
      });
    });
  });

  test('DevMockJsonPath should escape a quote in a key for JSONPath', () {
    final path = DevMockJsonPath.parse('a["it\'s"]');

    expect(path.toJsonPath(), r"$.a['it\'s']");
  });

  group('DevMockJsonPath', () {
    test('should read keys, indexes and quoted keys', () {
      // Act
      final path = DevMockJsonPath.parse('a.b[0]["x.y"].c');

      // Assert
      expect(path.segments, ['a', 'b', 0, 'x.y', 'c']);
      expect(
        path.find({
          'a': {
            'b': [
              {
                'x.y': {'c': null},
              },
            ],
          },
        }),
        (found: true, value: null),
      );
      expect(path.find({'a': 1}).found, isFalse);
    });

    test('should reject malformed paths', () {
      // Assert
      for (final source in ['a..b', '.a', 'a.', 'a[x]', 'a[0', 'a]']) {
        expect(
          () => DevMockJsonPath.parse(source),
          throwsFormatException,
          reason: source,
        );
      }
    });
  });
}
