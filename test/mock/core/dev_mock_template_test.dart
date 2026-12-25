import 'dart:math';

import 'package:devscope/src/mock/core/dev_mock_template.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime now = DateTime.utc(2026, 1, 2, 3, 4, 5);

DevMockTemplateContext context({int seed = 1}) => DevMockTemplateContext(
  now: now,
  random: Random(seed),
  method: 'POST',
  path: '/v1/orders/42',
  pathParams: const {'id': '42'},
  query: const {
    'page': '2',
    'tag': ['a', 'b'],
  },
  headers: const {'x-trace': 'trace-1'},
  body: const {
    'user': {'name': 'Test'},
    'items': [
      {'sku': 'SKU-1', 'qty': 3},
    ],
  },
  state: const {'attempts': 2},
  fake: const {'phone': '964-7700000001'},
  seq: 7,
);

String render(String source) => DevMockTemplate.parse(source).render(context());

void main() {
  group('DevMockTemplate parses into nodes', () {
    test('should keep text without tags as one literal node', () {
      // Act
      final template = DevMockTemplate.parse('plain text');

      // Assert
      expect(template.isLiteral, isTrue);
      expect(template.nodes.single, isA<DevMockTextNode>());
      expect(render('plain text'), 'plain text');
    });

    test('should parse helpers with their field, key and arguments', () {
      // Act
      final template = DevMockTemplate.parse(
        'Order {{request.pathParams.id}} at {{now plus=5m format="iso"}}',
      );

      // Assert
      expect(template.nodes, hasLength(4));
      final param = template.helpers.first;
      expect(param.helper, DevMockHelper.request);
      expect(param.field, DevMockRequestField.pathParams);
      expect(param.key, 'id');
      final time = template.helpers.last;
      expect(time.helper, DevMockHelper.now);
      expect(time.args, {'plus': '5m', 'format': 'iso'});
      expect(time.nowOffset, const Duration(minutes: 5));
    });

    test('should expose a body path for exporters', () {
      // Act
      final helper = DevMockTemplate.parse(
        '{{request.body.items[0].sku}}',
      ).helpers.single;

      // Assert
      expect(helper.bodyPath!.segments, ['items', 0, 'sku']);
      expect(helper.bodyPath!.toJsonPath(), r'$.items[0].sku');
    });

    test('should read an escaped brace as text', () {
      // Act
      final template = DevMockTemplate.parse(r'\{{uuid}} is literal');

      // Assert
      expect(template.isLiteral, isTrue);
      expect(render(r'\{{uuid}} is literal'), '{{uuid}} is literal');
    });
  });

  group('DevMockTemplate renders each helper', () {
    test('should render now in ISO, shifted, and as epoch numbers', () {
      // Assert
      expect(render('{{now}}'), '2026-01-02T03:04:05.000Z');
      expect(render('{{now plus=1d}}'), '2026-01-03T03:04:05.000Z');
      expect(render('{{now minus=90m}}'), '2026-01-02T01:34:05.000Z');
      expect(
        render('{{now format=epochMillis}}'),
        '${now.millisecondsSinceEpoch}',
      );
      expect(
        render('{{now format=epochSeconds}}'),
        '${now.millisecondsSinceEpoch ~/ 1000}',
      );
    });

    test('should render a version 4 uuid, the same for the same seed', () {
      // Act
      final first = DevMockTemplate.parse('{{uuid}}').render(context(seed: 3));
      final again = DevMockTemplate.parse('{{uuid}}').render(context(seed: 3));

      // Assert
      expect(
        first,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
            r'[0-9a-f]{12}$',
          ),
        ),
      );
      expect(again, first);
    });

    test('should render randomInt within its bounds', () {
      // Arrange
      final template = DevMockTemplate.parse('{{randomInt min=1 max=3}}');
      final ctx = context();

      // Act
      final values = {for (var i = 0; i < 60; i++) template.render(ctx)};

      // Assert
      expect(values, {'1', '2', '3'});
    });

    test('should render randomInt over the widest range allowed', () {
      // Arrange
      final template = DevMockTemplate.parse(
        '{{json randomInt min=-1 max=4294967294}}',
      );
      final ctx = context();

      // Act
      final values = [for (var i = 0; i < 20; i++) template.renderValue(ctx)];

      // Assert
      expect(
        values,
        everyElement(
          isA<int>()
              .having((value) => value, 'value', greaterThanOrEqualTo(-1))
              .having((value) => value, 'value', lessThanOrEqualTo(4294967294)),
        ),
      );
    });

    test('should render seq, state and fake values', () {
      // Assert
      expect(render('#{{seq}}'), '#7');
      expect(render('{{state.attempts}}'), '2');
      expect(render('{{fake.phone}}'), '964-7700000001');
      expect(render('[{{state.missing}}]'), '[]');
    });

    test('should render each part of the request', () {
      // Assert
      expect(render('{{request.method}}'), 'POST');
      expect(render('{{request.path}}'), '/v1/orders/42');
      expect(render('{{request.pathParams.id}}'), '42');
      expect(render('{{request.query.page}}'), '2');
      expect(render('{{request.query.tag}}'), '["a","b"]');
      expect(render('{{request.headers.X-Trace}}'), 'trace-1');
      expect(render('{{request.body.user.name}}'), 'Test');
      expect(render('{{request.body.items[0].qty}}'), '3');
      expect(render('{{request.body.nothing}}'), '');
      expect(render('{{request.body.user}}'), '{"name":"Test"}');
    });

    test('should keep the JSON type only for a whole {{json}} value', () {
      // Arrange
      final typed = DevMockTemplate.parse('{{json request.body.items[0].qty}}');
      final inText = DevMockTemplate.parse('qty={{json request.body.user}}');

      // Act & Assert
      expect(typed.isTypedValue, isTrue);
      expect(typed.renderValue(context()), 3);
      expect(DevMockTemplate.parse('{{json seq}}').renderValue(context()), 7);
      expect(
        DevMockTemplate.parse(
          '{{json randomInt min=5 max=5}}',
        ).renderValue(context()),
        5,
      );
      expect(
        DevMockTemplate.parse('{{json state.missing}}').renderValue(context()),
        isNull,
      );
      expect(inText.isTypedValue, isFalse);
      expect(inText.renderValue(context()), 'qty={"name":"Test"}');
      expect(DevMockTemplate.parse('{{seq}}').renderValue(context()), '7');
    });
  });

  group('DevMockTemplate rejects what it cannot run', () {
    for (final (source, expected) in [
      ('{{uuid', 'never closed'),
      ('{{}}', 'empty tag'),
      ('{{nope}}', 'unknown helper "nope"'),
      ('{{json}}', '"json" needs a helper'),
      ('{{now plus=soon}}', 'not a duration'),
      ('{{now format=year}}', 'format=year is unknown'),
      ('{{now zone=utc}}', 'unknown argument "zone"'),
      ('{{randomInt min=5 max=1}}', 'greater than max'),
      ('{{randomInt min=a}}', 'whole numbers'),
      ('{{randomInt min=0 max=4294967296}}', 'max - min must be under'),
      (
        '{{randomInt min=-9223372036854775808 max=9223372036854775807}}',
        'max - min must be under',
      ),
      ('{{uuid size=4}}', 'takes no arguments'),
      ('{{seq.count}}', 'has no fields'),
      ('{{state}}', 'write the key'),
      ('{{fake.}}', 'write the key'),
      ('{{request}}', 'write the part'),
      ('{{request.cookies.a}}', 'unknown request part "cookies"'),
      ('{{request.method.x}}', 'has no fields'),
      ('{{request.headers}}', 'write the name'),
      ('{{request.body.a..b}}', 'bad body path'),
      ('{{uuid extra}}', 'unexpected "extra"'),
      ('{{now plus=1m plus=2m}}', 'given twice'),
      ('{{now format="iso}}', 'never closed'),
    ]) {
      test('should reject $source', () {
        // Act & Assert
        expect(
          () => DevMockTemplate.parse(source),
          throwsA(
            isA<DevMockTemplateException>().having(
              (exception) => exception.message,
              'message',
              contains(expected),
            ),
          ),
        );
      });
    }
  });
}
