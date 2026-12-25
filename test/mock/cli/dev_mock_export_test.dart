import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/export/dev_mock_dart_exporter.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_exporter.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_templates.dart';
import 'package:devscope/src/mock/core/dev_mock_matcher.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

void main() {
  final small = '${Directory.current.path}/$cliFixtures/mocks_small';
  const goldens = 'test/mock/cli/goldens/wiremock';

  late Directory app;

  setUp(() => app = tempFolder('export'));
  tearDown(() => app.deleteSync(recursive: true));

  Object? readJson(String path) => jsonDecode(File(path).readAsStringSync());

  group('mock export wiremock', () {
    test('should write the golden mappings', () async {
      // Act
      final run = await runMock([
        'export',
        'wiremock',
        '--dir',
        small,
        '--out',
        '${app.path}/wiremock',
      ], root: app);

      // Assert
      expect(run.code, 0, reason: run.err);
      for (final name in [
        'health.json',
        'items.get.json',
        'pin.json',
        '_dev_scenarios.json',
        '_dev_unmatched.json',
      ]) {
        expect(
          readJson('${app.path}/wiremock/mappings/$name'),
          readJson('$goldens/mappings/$name'),
          reason: name,
        );
      }
      final export = readJson('${app.path}/wiremock/dev_export.json')! as Map;
      expect(
        export['scenarios'],
        (readJson('$goldens/dev_export_scenarios.json')! as Map)['scenarios'],
      );
      expect(export['image'], DevMockWireMockExporter.image);
      expect(export['notes'], isEmpty);
    });

    test('should put an IPv6 host in brackets in the compose file', () async {
      // Arrange
      copyFolder(small, '${app.path}/mocks');
      File('${app.path}/mocks/dev_mocks.yaml').writeAsStringSync(
        'version: 1\nserver: {host: "::1", port: 9090}\nfake: {phone: "1"}\n',
      );

      // Act
      await runMock(['export', 'wiremock', '--force'], root: app);

      // Assert
      expect(
        File(
          '${app.path}/mocks/.generated/wiremock/docker-compose.yml',
        ).readAsStringSync(),
        contains('- "[::1]:9090:8080"'),
      );
    });

    test('should escape an Arabic path and give Docker an address', () async {
      // Arrange
      Directory('${app.path}/mocks/endpoints').createSync(recursive: true);
      File('${app.path}/mocks/dev_mocks.yaml').writeAsStringSync(
        'version: 1\nserver: {host: localhost, port: 9090}\n',
      );
      for (final (name, path) in [
        ('exact', '/ملف/my%20file'),
        ('param', '/ملف/{id}'),
      ]) {
        File('${app.path}/mocks/endpoints/$name.yaml').writeAsStringSync(
          'request: {method: GET, path: "$path"}\n'
          'responses: [{name: ok}]\n',
        );
      }

      // Act
      final run = await runMock(['export', 'wiremock'], root: app);

      // Assert
      expect(run.code, 0, reason: run.err);
      final folder = '${app.path}/mocks/.generated/wiremock';
      String read(String file) => File('$folder/$file').readAsStringSync();
      expect(
        read('mappings/exact.json'),
        contains('"urlPath": "/%D9%85%D9%84%D9%81/my%20file"'),
      );
      expect(
        read('mappings/param.json'),
        contains('"urlPathTemplate": "/%D9%85%D9%84%D9%81/{id}"'),
      );
      expect(read('docker-compose.yml'), contains('"127.0.0.1:9090:8080"'));
    });

    for (final (host, url, isExposed) in [
      ('127.0.0.1', 'http://127.0.0.1:9090', false),
      ('::1', 'http://[::1]:9090', false),
      ('0.0.0.0', 'http://<this-computer-ip>:9090', true),
      ('::', 'http://<this-computer-ip>:9090', true),
      ('192.168.1.5', 'http://192.168.1.5:9090', true),
    ]) {
      test('should say in the README who reaches $host', () async {
        // Arrange
        copyFolder(small, '${app.path}/mocks');
        File('${app.path}/mocks/dev_mocks.yaml').writeAsStringSync(
          'version: 1\nserver: {host: "$host", port: 9090}\n'
          'fake: {phone: "1"}\n',
        );

        // Act
        await runMock(['export', 'wiremock', '--force'], root: app);

        // Assert
        final folder = '${app.path}/mocks/.generated/wiremock';
        final readme = File('$folder/README.md').readAsStringSync();
        expect(readme, contains('Base URL: `$url`'));
        expect(
          readme,
          contains(
            isExposed ? 'every device on the network' : 'this computer only',
          ),
        );
        expect(
          File('$folder/docker-compose.yml').readAsStringSync(),
          isExposed ? contains('WARNING') : isNot(contains('WARNING')),
        );
      });
    }

    test('should write a docker-compose.yml with the pinned image', () async {
      await runMock([
        'export',
        'wiremock',
        '--dir',
        small,
        '--out',
        '${app.path}/wiremock',
      ], root: app);

      final compose = File(
        '${app.path}/wiremock/docker-compose.yml',
      ).readAsStringSync();
      expect(compose, contains('image: wiremock/wiremock:3.13.2'));
      expect(compose, contains('"127.0.0.1:8089:8080"'));
      expect(compose, contains('./mappings:/home/wiremock/mappings'));
      expect(compose, contains('./__files:/home/wiremock/__files'));
      expect(compose, contains('--local-response-templating'));
      expect(compose, contains('--enable-stub-cors'));
      expect(compose, contains('name: dev-mocks-small-fake-api'));
      expect(compose, isNot(contains('WARNING')));
      expect(
        File('${app.path}/wiremock/README.md').readAsStringSync(),
        contains('`locked`'),
      );
    });

    test('should export the example mocks and list what it cannot', () async {
      final run = await runMock([
        'export',
        'wiremock',
        '--dir',
        '${Directory.current.path}/example/mocks',
        '--out',
        '${app.path}/wiremock',
      ], root: app);

      expect(run.code, 0, reason: run.err);
      expect(run.out, contains('cannot express'));
      expect(run.out, contains('{{seq}}'));
      final files = filesIn(Directory('${app.path}/wiremock'));
      expect(files.keys, contains('__files/bodies/products.json'));
      for (final entry in files.entries) {
        if (entry.key.endsWith('.json')) {
          expect(
            () => jsonDecode(entry.value),
            returnsNormally,
            reason: entry.key,
          );
        }
      }
    });

    test('should name the Compose project after the mocks', () {
      expect(
        DevMockWireMockExporter.projectName('Shop API', 'mocks'),
        'dev-mocks-shop-api',
      );
      expect(
        DevMockWireMockExporter.projectName(null, r'apps\shop\mocks'),
        'dev-mocks-mocks',
      );
      expect(DevMockWireMockExporter.projectName('', '/'), 'dev-mocks');
    });

    test('should delete only marker paths inside the output', () async {
      // Arrange: an export, then a crafted marker.
      final out = Directory('${app.path}/wiremock');
      await runMock([
        'export',
        'wiremock',
        '--dir',
        small,
        '--out',
        out.path,
      ], root: app);
      final victim = File('${app.path}/victim.txt')..writeAsStringSync('keep');
      File('${out.path}/.dev_export_files').writeAsStringSync(
        jsonEncode(['../victim.txt', r'..\victim.txt', '/etc/hosts']),
      );

      // Act
      final run = await runMock([
        'export',
        'wiremock',
        '--dir',
        small,
        '--out',
        out.path,
      ], root: app);

      // Assert
      expect(run.code, 0, reason: run.err);
      expect(victim.existsSync(), isTrue);
      expect(run.err, contains('Ignored "../victim.txt"'));
    });

    test('should remove stale files and refuse a foreign folder', () async {
      final out = Directory('${app.path}/wiremock');
      await runMock([
        'export',
        'wiremock',
        '--dir',
        small,
        '--out',
        out.path,
      ], root: app);
      final stale = File('${out.path}/mappings/old.json')
        ..writeAsStringSync('{}');
      final marker = File('${out.path}/.dev_export_files');
      marker.writeAsStringSync(
        jsonEncode([
          ...(jsonDecode(marker.readAsStringSync()) as List<Object?>),
          'mappings/old.json',
        ]),
      );

      await runMock([
        'export',
        'wiremock',
        '--dir',
        small,
        '--out',
        out.path,
      ], root: app);
      expect(stale.existsSync(), isFalse);

      final foreign = Directory('${app.path}/foreign')..createSync();
      File('${foreign.path}/keep.txt').writeAsStringSync('mine');
      final refused = await runMock([
        'export',
        'wiremock',
        '--dir',
        small,
        '--out',
        foreign.path,
      ], root: app);
      expect(refused.code, 1);
      expect(refused.err, contains('was not written by `mock export`'));
    });

    test('should not export mocks with errors', () async {
      await runMock(const ['init'], root: app);
      File('${app.path}/mocks/endpoints/bad.yaml').writeAsStringSync('x: [');

      final run = await runMock(const ['export', 'wiremock'], root: app);

      expect(run.code, 1);
      expect(run.err, contains('Not exported'));
    });

    test('should exit 64 for an unknown format', () async {
      final run = await runMock(const ['export', 'mockoon'], root: app);

      expect(run.code, 64);
      expect(run.err, contains('Use wiremock or dart'));
    });
  });

  group('DevMockWireMockTemplates', () {
    test('should translate matchers to WireMock patterns', () {
      expect(
        DevMockWireMockTemplates.pattern([
          DevMockMatcher(DevMockMatchOp.equals, 3),
        ]),
        {'equalTo': '3'},
      );
      expect(
        DevMockWireMockTemplates.pattern([
          DevMockMatcher(DevMockMatchOp.oneOf, ['a.b', 'c']),
        ]),
        {'matches': r'(?:a\.b|c)'},
      );
      expect(
        DevMockWireMockTemplates.pattern([
          DevMockMatcher(DevMockMatchOp.present, false),
        ]),
        {'absent': true},
      );
      expect(
        DevMockWireMockTemplates.pattern([
          DevMockMatcher(DevMockMatchOp.contains, 'x'),
          DevMockMatcher(DevMockMatchOp.notEquals, 'y'),
        ]),
        {
          'and': [
            {'contains': 'x'},
            {'doesNotMatch': 'y'},
          ],
        },
      );
      expect(
        DevMockWireMockTemplates.pattern([
          DevMockMatcher(DevMockMatchOp.lessThan, 3),
        ]),
        isNull,
      );
      // A missing query value or header passes notEquals in the mocks.
      expect(
        DevMockWireMockTemplates.pattern([
          DevMockMatcher(DevMockMatchOp.notEquals, 'y'),
        ], orAbsent: true),
        {
          'or': [
            {'absent': true},
            {'doesNotMatch': 'y'},
          ],
        },
      );
    });

    test('should translate templates to Handlebars', () {
      final notes = <String>[];
      final context = DevMockWireMockTemplateContext(
        endpointId: 'e',
        responseName: 'r',
        fake: const {'name': 'Test'},
        notes: notes,
      );

      expect(
        DevMockWireMockTemplates.text(
          'Hi {{fake.name}} {{uuid}} {{now minus=1d format=epochSeconds}} '
          '{{request.headers.x-request-id}} {{request.body.a.b[0]}} '
          r'\{{literal}}',
          context,
        ),
        "Hi Test {{randomValue type='UUID'}} "
        "{{now offset='-1 days' format='unix'}} "
        "{{request.headers.x-request-id}} "
        "{{jsonPath request.body '\$.a.b[0]'}} "
        r'\{{literal}}',
      );
      expect(notes, isEmpty);
      expect(DevMockWireMockTemplates.text('{{seq}}', context), '1');
      expect(notes.single, contains('{{seq}}'));
    });
  });

  group('mock export dart', () {
    test('should write a const map with a gated getter', () async {
      final out = '${app.path}/lib/debug/dev_mocks.g.dart';

      final run = await runMock([
        'export',
        'dart',
        '--dir',
        small,
        '--out',
        out,
      ], root: app);

      expect(run.code, 0, reason: run.err);
      final text = File(out).readAsStringSync();
      expect(text, startsWith(DevMockDartExporter.header));
      expect(
        text,
        contains(
          'const Map<String, String> devGeneratedMocks = <String, String>{',
        ),
      );
      expect(text, contains('DebugKit.isEnabled'));
      expect(text, contains("  'endpoints/pin.yaml':"));
      final sentinel = text.indexOf(
        "  '__dev_mocks_sentinel__': 'devscope mock data',",
      );
      expect(sentinel, greaterThan(0));
      expect(sentinel, lessThan(text.indexOf("  'endpoints/")));
      expect(
        text,
        contains(r"""'      attempt: "{{json state.attempts}}"\n'"""),
      );
      expect(text, isNot(contains('import ')));
    });

    test('should escape Dart string literals', () {
      expect(
        DevMockDartExporter.literal("a'b\$c\\d\n\t\u0001"),
        r"'a\'b\$c\\d\n\t\u{1}'",
      );
    });

    test('should write a file the Dart analyzer accepts', () async {
      final out = '${app.path}/dev_mocks.g.dart';
      await runMock([
        'export',
        'dart',
        '--dir',
        '${Directory.current.path}/example/mocks',
        '--out',
        out,
      ], root: app);

      final result = await Process.run('dart', [
        'analyze',
        '--fatal-infos',
        out,
      ]);

      expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    });

    test('should refuse to replace a file it did not write', () async {
      final out = File('${app.path}/mine.dart')..writeAsStringSync('// mine');

      final run = await runMock([
        'export',
        'dart',
        '--dir',
        small,
        '--out',
        out.path,
      ], root: app);

      expect(run.code, 1);
      expect(out.readAsStringSync(), '// mine');
    });
  });
}
