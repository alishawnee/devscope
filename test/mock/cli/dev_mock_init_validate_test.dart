import 'dart:convert';
import 'dart:io';

import 'package:devscope/dev_mocks.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

void main() {
  late Directory app;

  setUp(() => app = tempFolder('init'));
  tearDown(() => app.deleteSync(recursive: true));

  File appFile(String path) => File('${app.path}/$path');

  group('mock', () {
    test('should print the commands and exit 64 without a command', () async {
      final run = await runMock(const [], root: app);

      expect(run.code, 64);
      expect(run.err, contains('Commands:'));
      for (final name in [
        'init', 'validate', 'import', 'record', 'export', 'serve', //
        'start', 'stop', 'scenario',
      ]) {
        expect(run.err, contains('  $name'));
      }
    });

    test('should exit 0 for --help and help <command>', () async {
      expect((await runMock(const ['--help'], root: app)).code, 0);
      final help = await runMock(const ['help', 'serve'], root: app);
      expect(help.code, 0);
      expect(help.out, contains('--scenario'));
    });

    test('should exit 64 with a suggestion for an unknown command', () async {
      final run = await runMock(const ['valdate'], root: app);

      expect(run.code, 64);
      expect(run.err, contains('Did you mean "validate"?'));
    });

    test('should print every command help with --help, exit 0', () async {
      for (final name in [
        'init', 'validate', 'import', 'record', 'export', 'serve', //
        'start', 'stop', 'scenario',
      ]) {
        final run = await runMock([name, '--help'], root: app);
        expect(run.code, 0, reason: name);
        expect(run.out, contains('Usage: dart run devscope:mock'));
      }
    });

    test('should exit 64 for an unknown option, with the usage', () async {
      final run = await runMock(const ['validate', '--jsn'], root: app);

      expect(run.code, 64);
      expect(run.err, contains('Did you mean --json?'));
      expect(run.err, contains('Usage:'));
    });
  });

  group('mock init', () {
    test('should write a starter folder that validates', () async {
      // Act
      final init = await runMock(const ['init'], root: app);
      final validate = await runMock(const ['validate'], root: app);

      // Assert
      expect(init.code, 0);
      for (final path in [
        'mocks/dev_mocks.yaml',
        'mocks/endpoints/example.yaml',
        'mocks/scenarios/happy_path.yaml',
        'mocks/.gitignore',
      ]) {
        expect(appFile(path).existsSync(), isTrue, reason: path);
        expect(init.out, contains('wrote $path'));
      }
      expect(
        appFile('mocks/.gitignore').readAsStringSync(),
        contains('.generated/'),
      );
      expect(validate.code, 0, reason: validate.err);
      expect(validate.out, contains('1 endpoints, 1 scenarios, 0 errors'));
    });

    test('should keep files that are there unless --force', () async {
      await runMock(const ['init', '--dir', 'api_mocks'], root: app);
      appFile('api_mocks/dev_mocks.yaml').writeAsStringSync('version: 1\n');

      final again = await runMock(const [
        'init',
        '--dir',
        'api_mocks',
      ], root: app);
      expect(again.out, contains('kept  api_mocks/dev_mocks.yaml'));
      expect(
        appFile('api_mocks/dev_mocks.yaml').readAsStringSync(),
        'version: 1\n',
      );

      await runMock(const ['init', '--dir', 'api_mocks', '--force'], root: app);
      expect(
        appFile('api_mocks/dev_mocks.yaml').readAsStringSync(),
        contains('redaction: strict'),
      );
    });
  });

  group('mock validate', () {
    test('should exit 0 for the example mocks', () async {
      final run = await runMock([
        'validate',
        '--dir',
        '${Directory.current.path}/example/mocks',
      ], root: app);

      expect(run.code, 0, reason: run.err);
    });

    test('should exit 1 and name the file for an error', () async {
      // Arrange
      await runMock(const ['init'], root: app);
      appFile('mocks/endpoints/broken.yaml').writeAsStringSync('''
request: {method: GET, path: /broken}
responses:
  - name: ok
    status: 999
''');

      // Act
      final run = await runMock(const ['validate'], root: app);

      // Assert
      expect(run.code, 1);
      expect(run.err, contains('endpoints/broken.yaml'));
      expect(run.out, contains('1 errors'));
    });

    test('should exit 1 on real-looking personal data', () async {
      await runMock(const ['init'], root: app);
      appFile('mocks/endpoints/user.yaml').writeAsStringSync('''
request: {method: GET, path: /user}
responses:
  - name: ok
    body: {phone: "+9647814926305"}
''');

      final run = await runMock(const ['validate'], root: app);

      expect(run.code, 1);
      expect(run.err, contains('endpoints/user.yaml'));
    });

    test('should print JSON with --json', () async {
      await runMock(const ['init'], root: app);
      appFile('mocks/endpoints/broken.yaml').writeAsStringSync('nope: [');

      final run = await runMock(const ['validate', '--json'], root: app);

      expect(run.code, 1);
      final json = jsonObject(run.out);
      expect(json['ok'], isFalse);
      expect(json['errors'], greaterThan(0));
      final issues = json['issues']! as List<Object?>;
      expect(
        issues.cast<Map<String, Object?>>().map((issue) => issue['file']),
        contains('endpoints/broken.yaml'),
      );
      expect(jsonEncode(json), isNotEmpty);
    });

    test('should exit 1 when there is no dev_mocks.yaml', () async {
      final text = await runMock(const ['validate'], root: app);
      final json = await runMock(const ['validate', '--json'], root: app);

      expect(text.code, 1);
      expect(text.err, contains('mock init'));
      expect(json.code, 1);
      expect(jsonObject(json.out)['ok'], isFalse);
    });
  });

  group('DevMockFolder', () {
    test('should read the mock files only', () {
      final folder = DevMockFolder(Directory('${app.path}/mocks'))
        ..write('dev_mocks.yaml', 'version: 1\n')
        ..write('endpoints/a.yaml', 'id: a\n')
        ..write('bodies/a.json', '{}\n')
        ..write('scenarios/s.yaml', 'id: s\n')
        ..write('README.md', '# notes\n')
        ..write('endpoints/README.md', '# endpoints\n')
        ..write('tools/run.sh', 'echo\n')
        ..write('.generated/x.json', '{}\n');

      expect(folder.readFiles().keys, [
        'bodies/a.json',
        'dev_mocks.yaml',
        'endpoints/a.yaml',
        'scenarios/s.yaml',
      ]);
    });

    test('should report a file that is not UTF-8, and never write over '
        'it', () async {
      final folder = DevMockFolder(Directory('${app.path}/mocks'))
        ..write('dev_mocks.yaml', 'version: 1\n')
        ..write('endpoints/a/get.yaml', [0x63, 0x61, 0x66, 0xE9]);
      File('${app.path}/a.har').writeAsStringSync(
        '{"log": {"entries": [{"request": {"method": "GET", '
        '"url": "https://h.io/a"}, "response": {"status": 200, '
        '"content": {"mimeType": "application/json", "text": "{}"}}}]}}',
      );

      final set = folder.load();
      final run = await runMock(['import', 'har', 'a.har'], root: app);

      expect(set.errors.single.file, 'endpoints/a/get.yaml');
      expect(set.errors.single.message, contains('not UTF-8'));
      expect(folder.fileAt('endpoints/a/get.yaml').lengthSync(), 4);
      expect(run.code, 1, reason: 'the folder still has the error');
      expect(folder.readFiles().keys, contains('endpoints/a/get_2.yaml'));
    });

    test('should refuse paths that leave the folder', () {
      final folder = DevMockFolder(Directory('${app.path}/mocks'));

      for (final path in [
        '../x.json',
        r'..\x.json',
        r'bodies\..\..\x.json',
        '/etc/hosts',
        r'\x',
        '~/x',
        r'C:\x',
        '',
      ]) {
        expect(
          () => folder.fileAt(path),
          throwsA(isA<FileSystemException>()),
          reason: path,
        );
      }
      expect(
        devMockRelativePath(
          folder.directory.path,
          folder.fileAt(r'bodies\a.json').path,
        ),
        'bodies/a.json',
      );
      expect(devMockSafeRelativePath(r'./bodies\a.json'), 'bodies/a.json');
    });

    test('should use the core rule for what a mock file is', () {
      for (final path in [
        'dev_mocks.yaml',
        'endpoints/a.yaml',
        'endpoints/README.md',
        'bodies/notes.MD',
        'tools/run.sh',
      ]) {
        expect(
          DevMockFolder.isMockFile(path),
          DevMockSet.isMockFile(path),
          reason: path,
        );
      }
    });
  });
}
