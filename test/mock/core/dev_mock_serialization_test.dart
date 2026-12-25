import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/core/dev_mock_duration.dart';
import 'package:devscope/src/mock/core/dev_mock_yaml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import 'mock_test_helpers.dart';

void main() {
  group('Mock models round-trip through YAML', () {
    final set = loadExampleMocks();

    test('should read back every example endpoint the same', () {
      for (final endpoint in set.endpoints) {
        // Act
        final yaml = endpoint.toYaml();
        final again = DevMockParser.endpoint(
          yaml,
          file: endpoint.file,
          fakeKeys: set.manifest.fake.keys.toSet(),
        );

        // Assert
        expect(again.issues, isEmpty, reason: '${endpoint.id}\n$yaml');
        expect(again.value!.toJson(), endpoint.toJson(), reason: yaml);
      }
    });

    test('should read back the manifest and scenarios the same', () {
      // Act
      final manifest = DevMockParser.manifest(set.manifest.toYaml());

      // Assert
      expect(manifest.issues, isEmpty);
      expect(manifest.value!.toJson(), set.manifest.toJson());
      for (final scenario in set.scenarios) {
        final again = DevMockParser.scenario(
          scenario.toYaml(),
          file: scenario.file,
        );
        expect(again.value!.toJson(), scenario.toJson());
      }
    });

    test('should write the whole set back to files that read the same', () {
      // Act
      final files = set.toFiles();
      final again = DevMockSet.load(files);

      // Assert
      expect(files.keys, containsAll(set.files.keys));
      expect(again.issues, isEmpty, reason: again.issues.join('\n'));
      expect(again.toJson(), set.toJson());
    });

    test('should keep key order and minimal defaults', () {
      // Arrange
      final endpoint = set.endpoint('auth.pin_confirm')!;

      // Act
      final json = endpoint.toJson();

      // Assert
      expect(json.keys, ['id', 'description', 'request', 'state', 'responses']);
      expect((json['responses']! as List<Object?>).first, {
        'name': 'locked',
        'status': 423,
        'when': {
          'state': {
            'pin_attempts': {'greaterThan': 1},
          },
        },
        'body': {'error': 'pin_locked', 'unlockAt': '{{now plus=30m}}'},
      });
    });

    test('should round-trip an endpoint built in code', () {
      // Arrange
      final endpoint = DevMockEndpoint(
        id: 'built',
        request: DevMockRoute(methods: ['get', 'post'], pathPattern: r'/x/\d+'),
        responseOrder: DevMockResponseOrder.firstMatch,
        responses: [
          DevMockResponse(
            name: 'special values',
            status: 418,
            when: DevMockWhen(
              query: [
                DevMockCondition('q', [
                  DevMockMatcher(DevMockMatchOp.oneOf, ['true', 'null', '1']),
                ]),
              ],
              body: [
                DevMockCondition('a.b[0]', [
                  DevMockMatcher(DevMockMatchOp.equals, {'deep': true}),
                ]),
              ],
            ),
            headers: const {'X-Quote': 'it\'s "quoted": yes # no comment'},
            body: const {
              'multi': 'line one\nline two',
              'empty': <Object?>[],
              'nested': [
                [1, 2],
                {'k': null},
              ],
              'reserved': 'no',
              'number text': '0012',
              'unicode': 'مرحبا ✓',
            },
            delay: const DevMockDelay.range(
              Duration(milliseconds: 100),
              Duration(seconds: 2),
            ),
            setState: const {
              'n': DevMockStateUpdate(DevMockStateOp.add, 2),
              's': DevMockStateUpdate(DevMockStateOp.set, 'reset'),
            },
          ),
        ],
      );

      // Act
      final yaml = endpoint.toYaml();
      final again = DevMockParser.endpoint(yaml, file: 'endpoints/built.yaml');

      // Assert
      expect(again.issues, isEmpty, reason: yaml);
      expect(again.value!.toJson(), endpoint.toJson(), reason: yaml);
    });
  });

  group('DevMockYaml', () {
    test('should quote only what YAML would misread', () {
      // Act
      final yaml = DevMockYaml.encode({
        'plain': 'hello world',
        'path': '/v1/items',
        'template': '/v1/{id}',
        'bool text': 'true',
        'number text': '42',
        'colon': 'a: b',
        'empty': '',
      });

      // Assert
      expect(yaml, contains('plain: hello world\n'));
      expect(yaml, contains('path: /v1/items\n'));
      expect(yaml, contains('template: "/v1/{id}"\n'));
      expect(yaml, contains('bool text: "true"\n'));
      expect(yaml, contains('number text: "42"\n'));
      expect(yaml, contains('colon: "a: b"\n'));
      expect(yaml, contains('empty: ""\n'));
      expect(loadYaml(yaml), {
        'plain': 'hello world',
        'path': '/v1/items',
        'template': '/v1/{id}',
        'bool text': 'true',
        'number text': '42',
        'colon': 'a: b',
        'empty': '',
      });
    });

    test('should write lists of maps and scalars', () {
      // Act
      final yaml = DevMockYaml.encode([
        {
          'a': 1,
          'b': [true, null],
        },
        2.5,
        <Object?>[],
      ]);

      // Assert
      expect(loadYaml(yaml), [
        {
          'a': 1,
          'b': [true, null],
        },
        2.5,
        <Object?>[],
      ]);
    });
  });

  group('DevMockDurations', () {
    test('should refuse what is no finite duration', () {
      for (final value in [
        double.nan,
        double.infinity,
        '${'9' * 400}s',
        '99999999999d',
        1 << 62,
        -1,
      ]) {
        expect(DevMockDurations.tryParse(value), isNull, reason: '$value');
      }
      expect(DevMockDurations.tryParse(250), const Duration(milliseconds: 250));
      expect(DevMockDurations.tryParse('30d'), const Duration(days: 30));
    });

    test('should parse every unit and format the shortest form', () {
      // Assert
      expect(
        DevMockDurations.tryParse('300ms'),
        const Duration(milliseconds: 300),
      );
      expect(
        DevMockDurations.tryParse('1.5s'),
        const Duration(milliseconds: 1500),
      );
      expect(DevMockDurations.tryParse('2m'), const Duration(minutes: 2));
      expect(DevMockDurations.tryParse('1h'), const Duration(hours: 1));
      expect(DevMockDurations.tryParse('1d'), const Duration(days: 1));
      expect(DevMockDurations.tryParse(250), const Duration(milliseconds: 250));
      expect(DevMockDurations.tryParse('soon'), isNull);
      expect(DevMockDurations.tryParse(-1), isNull);
      expect(DevMockDurations.format(const Duration(seconds: 90)), '90s');
      expect(DevMockDurations.format(const Duration(minutes: 120)), '2h');
      expect(
        DevMockDurations.format(const Duration(milliseconds: 1500)),
        '1500ms',
      );
      expect(DevMockDurations.format(Duration.zero), '0ms');
    });
  });
}
