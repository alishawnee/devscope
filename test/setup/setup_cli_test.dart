// Runs `bin/setup.dart` as a real process in a temporary app folder, to
// check the command is wired to `runDebugKitSetup` (its exit code and
// output reach the shell). The cases are in debug_kit_setup_command_test.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final script = '${Directory.current.path}/bin/setup.dart';
  const setupFolder = 'lib/core/debug/devscope';
  const pubspec = '''
name: demo_app
dependencies:
  flutter:
    sdk: flutter
  dio: ^5.4.0
  devscope:
    path: ../devscope
''';
  late Directory app;

  setUp(() => app = Directory.systemTemp.createTempSync('dev_setup_cli_'));
  tearDown(() => app.deleteSync(recursive: true));

  Future<ProcessResult> runSetup([List<String> arguments = const []]) =>
      Process.run('dart', [
        'run',
        script,
        ...arguments,
      ], workingDirectory: app.path);

  File appFile(String path) => File('${app.path}/$path');

  void writePubspec() => appFile('pubspec.yaml').writeAsStringSync(pubspec);

  group('dart run devscope:setup', () {
    test(
      'should write the setup files for the libraries the app uses',
      () async {
        // Arrange
        writePubspec();

        // Act
        final result = await runSetup();

        // Assert
        expect(result.exitCode, 0, reason: '${result.stderr}');
        expect(result.stdout, contains('devscope setup for demo_app'));
        for (final name in [
          'devscope_setup.dart',
          'app_debug_modules.dart',
          'app_debug_quick_actions.dart',
          'debug_dio.dart',
        ]) {
          expect(
            appFile('$setupFolder/$name').existsSync(),
            isTrue,
            reason: name,
          );
          expect(result.stdout, contains('wrote $setupFolder/$name'));
        }
        expect(
          appFile('$setupFolder/debug_bloc_observer.dart').existsSync(),
          isFalse,
        );
        expect(appFile('pubspec.yaml').readAsStringSync(), pubspec);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('should stop with a clear message when there is no pubspec', () async {
      // Arrange

      // Act
      final result = await runSetup();

      // Assert
      expect(result.exitCode, 66);
      expect(result.stderr, contains('No pubspec.yaml here'));
      expect(Directory('${app.path}/lib').existsSync(), isFalse);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
