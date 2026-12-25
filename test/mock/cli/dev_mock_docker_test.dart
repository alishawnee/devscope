import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

void main() {
  final small = '${Directory.current.path}/$cliFixtures/mocks_small';

  late Directory app;
  late List<List<String>> calls;

  setUp(() {
    app = tempFolder('docker');
    copyFolder(small, '${app.path}/mocks');
    calls = [];
  });
  tearDown(() => app.deleteSync(recursive: true));

  Future<ProcessResult> fakeDocker(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) async {
    calls.add([executable, ...arguments]);
    return ProcessResult(1, 0, 'ok', '');
  }

  Future<ProcessResult> noDocker(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) async => throw const ProcessException('docker', [], 'not found', 2);

  group('mock start', () {
    test('should export, then start WireMock on the new stubs', () async {
      final run = await runMock(
        const ['start'],
        root: app,
        runProcess: fakeDocker,
      );

      expect(run.code, 0, reason: run.err);
      final compose =
          '${app.path}/mocks/.generated/wiremock/docker-compose.yml';
      expect(File(compose).existsSync(), isTrue);
      expect(calls, [
        ['docker', 'compose', 'version'],
        ['docker', 'compose', '-f', compose, 'up', '-d', '--force-recreate'],
      ]);
      expect(run.out, contains('http://127.0.0.1:8089'));
    });

    test('should explain how to go on without Docker', () async {
      final run = await runMock(
        const ['start'],
        root: app,
        runProcess: noDocker,
      );

      expect(run.code, 1);
      expect(run.err, contains('Docker is not installed'));
      expect(run.err, contains('mock serve'));
    });

    test('should report a failing docker compose', () async {
      final run = await runMock(
        const ['start'],
        root: app,
        runProcess: (executable, arguments, {workingDirectory}) async =>
            arguments.contains('up')
            ? ProcessResult(1, 1, '', 'Cannot connect to the Docker daemon')
            : ProcessResult(1, 0, '', ''),
      );

      expect(run.code, 1);
      expect(run.err, contains('Cannot connect to the Docker daemon'));
    });
  });

  group('mock stop', () {
    test('should run docker compose down', () async {
      await runMock(const ['export', 'wiremock'], root: app);

      final run = await runMock(
        const ['stop'],
        root: app,
        runProcess: fakeDocker,
      );

      expect(run.code, 0, reason: run.err);
      expect(calls.last, contains('down'));
      expect(run.out, contains('WireMock stopped.'));
    });

    test('should ask for an export when there is none', () async {
      final run = await runMock(
        const ['stop'],
        root: app,
        runProcess: fakeDocker,
      );

      expect(run.code, 1);
      expect(run.err, contains('export wiremock'));
      expect(calls, isEmpty);
    });
  });
}
