import 'dart:convert';
import 'dart:io';

import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_yaml_merge.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

/// A hand-written endpoint file, with comments everywhere.
const String _handWritten = '''
# The shop's items.
id: items
request: {method: GET, path: /v1/items} # one line

responses:
  # The happy answer.
  - name: ok
    body: {x: 1} # inline note

  # When the shop is closed.
  - name: closed
    status: 503

# Kept for the end.
description: Lists the items
''';

void main() {
  group('devMockMergeResponsesIntoYaml', () {
    test('should add a response and leave every other line', () {
      // Act
      final merged = devMockMergeResponsesIntoYaml(
        _handWritten,
        replaced: {},
        added: [
          {
            'name': 'gone',
            'status': 410,
            'body': {'error': 'gone'},
          },
        ],
      );

      // Assert
      expect(
        merged,
        _handWritten.replaceFirst(
          '    status: 503\n',
          '    status: 503\n'
              '  - name: gone\n'
              '    status: 410\n'
              '    body:\n'
              '      error: gone\n',
        ),
      );
    });

    test('should replace one response and keep the comments around it', () {
      // Act
      final merged = devMockMergeResponsesIntoYaml(
        _handWritten,
        replaced: {
          0: {'name': 'ok', 'status': 201},
        },
        added: [],
      )!;

      // Assert
      expect(merged, contains('# The happy answer.\n  - name: ok\n'));
      expect(merged, contains('    status: 201\n\n  # When the shop'));
      expect(merged, isNot(contains('inline note')));
    });

    test('should edit a list that is not indented, and CRLF lines', () {
      // Act
      final merged = devMockMergeResponsesIntoYaml(
        'request: {method: GET, path: /a}\r\n'
        'responses:\r\n- name: ok\r\n  body: 1',
        replaced: {},
        added: [
          {'name': 'two', 'body': 2},
        ],
      );

      // Assert
      expect(merged, endsWith('  body: 1\r\n- name: two\r\n  body: 2\r\n'));
    });

    test('should edit a file with both kinds of line ending', () {
      // Act
      final merged = devMockMergeResponsesIntoYaml(
        'request: {method: GET, path: /a}\r\n# note\n'
        'responses:\n  - name: ok\n    body: 1\n',
        replaced: {},
        added: [
          {'name': 'two'},
        ],
      );

      // Assert
      expect(
        merged,
        endsWith(
          '# note\nresponses:\n  - name: ok\n'
          '    body: 1\n  - name: two\r\n',
        ),
      );
    });

    test('should leave flow style to the caller', () {
      for (final content in [
        '{request: {method: GET, path: /a}, responses: [{name: ok}]}',
        'request: {method: GET, path: /a}\nresponses: [{name: ok}]\n',
        'not: [closed',
      ]) {
        expect(
          devMockMergeResponsesIntoYaml(
            content,
            replaced: {},
            added: [
              {'name': 'two'},
            ],
          ),
          isNull,
          reason: content,
        );
      }
    });
  });

  group('mock import into a file written by hand', () {
    late Directory app;

    setUp(() => app = tempFolder('merge'));
    tearDown(() => app.deleteSync(recursive: true));

    File endpointFile() => File('${app.path}/mocks/endpoints/items.yaml');

    void write(String content) {
      endpointFile()
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(content);
      File(
        '${app.path}/mocks/dev_mocks.yaml',
      ).writeAsStringSync('version: 1\n');
    }

    Future<void> import(List<(String, int)> calls, {bool force = false}) async {
      File('${app.path}/calls.har').writeAsStringSync(
        jsonEncode({
          'log': {
            'entries': [
              for (final (method, status) in calls)
                {
                  'request': {
                    'method': method,
                    'url': 'https://shop.test/v1/items',
                  },
                  'response': {
                    'status': status,
                    'headers': <Object>[],
                    'content': {
                      'mimeType': 'application/json',
                      'text': '{"from":"$method $status"}',
                    },
                  },
                },
            ],
          },
        }),
      );
      final run = await runMock([
        'import',
        'har',
        'calls.har',
        if (force) '--force',
      ], root: app);
      expect(run.code, 0, reason: run.err + run.out);
    }

    List<String> names() => [
      for (final response in DevMockParser.endpoint(
        endpointFile().readAsStringSync(),
        file: 'endpoints/items.yaml',
      ).value!.responses)
        response.name,
    ];

    test('should keep every comment', () async {
      // Arrange
      write(_handWritten);

      // Act
      await import([('GET', 404)]);

      // Assert
      final content = endpointFile().readAsStringSync();
      for (final comment in [
        "# The shop's items.",
        '# one line',
        '# The happy answer.',
        '# inline note',
        '# When the shop is closed.',
        '# Kept for the end.',
      ]) {
        expect(content, contains(comment));
      }
      expect(names(), ['ok', 'closed', 'not_found']);
    });

    test(
      'should replace only the response of the same name with --force',
      () async {
        // Arrange
        write(_handWritten);

        // Act
        await import([('GET', 200)], force: true);

        // Assert
        final content = endpointFile().readAsStringSync();
        expect(content, contains('GET 200'));
        expect(content, contains('# When the shop is closed.'));
        expect(names(), ['ok', 'closed']);
      },
    );

    test('should write a flow style file whole', () async {
      // Arrange
      write(
        '# Top note.\n'
        'request: {method: GET, path: /v1/items}\n'
        'responses: [{name: ok, body: 1}]\n',
      );

      // Act
      await import([('GET', 404)]);

      // Assert
      expect(endpointFile().readAsStringSync(), startsWith('# Top note.\n'));
      expect(names(), ['ok', 'not_found']);
    });

    test('should keep the answers of two methods of one file', () async {
      // Arrange
      write(
        'request: {method: [GET, POST], path: /v1/items}\n'
        'responses:\n  - name: ok\n    body: 1\n',
      );

      // Act
      await import([('GET', 404), ('POST', 409)]);

      // Assert
      expect(names(), hasLength(3));
    });
  });
}
