import 'dart:io';

import 'package:devscope/src/setup/debug_kit_setup_command.dart';
import 'package:devscope/src/setup/debug_kit_setup_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory app;
  late StringBuffer out;
  late StringBuffer err;
  late List<List<String>> formatted;

  const pubspecWithDio = '''
name: shop_app
dependencies:
  flutter:
    sdk: flutter
  dio: ^5.4.0
  devscope: ^0.1.0
''';

  setUp(() {
    app = Directory.systemTemp.createTempSync('debug_kit_setup_command');
    out = StringBuffer();
    err = StringBuffer();
    formatted = [];
  });
  tearDown(() => app.deleteSync(recursive: true));

  Future<int> run(List<String> arguments) => runDebugKitSetup(
    arguments,
    root: app,
    out: out,
    err: err,
    formatFiles: (paths) async => formatted.add(paths),
  );

  void writePubspec(String text) =>
      File('${app.path}/pubspec.yaml').writeAsStringSync(text);

  File setupFile(String name) =>
      File('${app.path}/${DebugKitSetupGenerator.defaultFolder}/$name');

  group('runDebugKitSetup writes the setup files', () {
    test(
      'should write the files for the app libraries and format them',
      () async {
        // Arrange
        writePubspec(pubspecWithDio);

        // Act
        final code = await run([]);

        // Assert
        expect(code, 0);
        expect(setupFile('devscope_setup.dart').existsSync(), isTrue);
        expect(setupFile('debug_dio.dart').existsSync(), isTrue);
        expect(out.toString(), contains('devscope setup for shop_app'));
        expect(out.toString(), contains('dio'));
        expect(formatted.single, everyElement(endsWith('.dart')));
        expect(formatted.single.first, startsWith(app.path));
        expect(err.toString(), isEmpty);
      },
    );

    test('should keep a file the app edited, unless forced', () async {
      // Arrange
      writePubspec(pubspecWithDio);
      await run([]);
      setupFile('debug_dio.dart').writeAsStringSync('// edited');

      // Act
      await run([]);
      final keptText = setupFile('debug_dio.dart').readAsStringSync();
      await run(['--force']);

      // Assert
      expect(keptText, '// edited');
      expect(out.toString(), contains('kept  '));
      expect(
        setupFile('debug_dio.dart').readAsStringSync(),
        isNot('// edited'),
      );
    });

    test('should write into the folder given with --folder', () async {
      // Arrange
      writePubspec(pubspecWithDio);

      // Act
      final code = await run(['--folder=lib/tools/debug']);

      // Assert
      expect(code, 0);
      expect(
        File('${app.path}/lib/tools/debug/devscope_setup.dart').existsSync(),
        isTrue,
      );
    });

    test('should write into a folder with spaces as a plain path', () async {
      // Arrange
      writePubspec(pubspecWithDio);

      // Act
      final code = await run(['--folder=lib/debug tools']);

      // Assert
      expect(code, 0);
      expect(
        File('${app.path}/lib/debug tools/devscope_setup.dart').existsSync(),
        isTrue,
      );
    });

    test('should warn when the pubspec does not list devscope', () async {
      // Arrange
      writePubspec(
        'name: shop_app\ndependencies:\n  flutter:\n    sdk: flutter\n',
      );

      // Act
      final code = await run([]);

      // Assert
      expect(code, 0);
      expect(err.toString(), contains('does not list devscope'));
    });
  });

  group('runDebugKitSetup refuses what it cannot do', () {
    test('should print the usage and write nothing for --help', () async {
      // Arrange
      writePubspec(pubspecWithDio);

      // Act
      final code = await run(['--help']);

      // Assert
      expect(code, 0);
      expect(out.toString(), contains('Usage: dart run devscope:setup'));
      expect(setupFile('devscope_setup.dart').existsSync(), isFalse);
    });

    test('should exit 64 with the usage for a bad argument', () async {
      // Arrange
      writePubspec(pubspecWithDio);

      // Act
      final code = await run(['--folder=../outside']);

      // Assert
      expect(code, 64);
      expect(err.toString(), contains('Usage:'));
    });

    for (final folder in ['lib/debug#1', 'lib/debug?x', 'lib/de%2Fbug']) {
      test('should exit 64 for the folder $folder', () async {
        // Arrange
        writePubspec(pubspecWithDio);

        // Act
        final code = await run(['--folder=$folder']);

        // Assert
        expect(code, 64);
        expect(err.toString(), contains('#, ? or %'));
        expect(Directory('${app.path}/lib').existsSync(), isFalse);
      });
    }

    test('should exit 66 when the folder has no pubspec', () async {
      // Arrange

      // Act
      final code = await run([]);

      // Assert
      expect(code, 66);
      expect(err.toString(), contains('No pubspec.yaml here'));
    });

    test('should exit 65 for a pubspec that is not YAML', () async {
      // Arrange
      writePubspec('name: [unclosed');

      // Act
      final code = await run([]);

      // Assert
      expect(code, 65);
      expect(err.toString(), contains('Could not read pubspec.yaml'));
    });

    test('should refuse a folder a link under lib/ takes out of it', () async {
      // Arrange
      writePubspec(pubspecWithDio);
      final outside = Directory.systemTemp.createTempSync('debug_kit_outside');
      addTearDown(() => outside.deleteSync(recursive: true));
      Directory('${app.path}/lib').createSync();
      Link('${app.path}/lib/escape').createSync(outside.path);

      // Act
      final code = await run(['--folder=lib/escape/debug']);

      // Assert
      expect(code, 64);
      expect(err.toString(), contains('symbolic link'));
      expect(outside.listSync(), isEmpty);
    });

    test('should accept a link that stays inside lib/', () async {
      // Arrange
      writePubspec(pubspecWithDio);
      Directory('${app.path}/lib/real').createSync(recursive: true);
      Link('${app.path}/lib/alias').createSync('${app.path}/lib/real');

      // Act
      final code = await run(['--folder=lib/alias/debug']);

      // Assert
      expect(code, 0);
    });

    test('should say so when the files cannot be formatted', () async {
      // Arrange
      writePubspec(pubspecWithDio);

      // Act
      final code = await runDebugKitSetup(
        const [],
        root: app,
        out: out,
        err: err,
        formatFiles: (paths) async => throw const ProcessException('dart', []),
      );

      // Assert
      expect(code, 0);
      expect(err.toString(), contains('could not be formatted'));
      expect(setupFile('devscope_setup.dart').existsSync(), isTrue);
    });

    test(
      'should exit 74 and list what it wrote when a file cannot be written',
      () async {
        // Arrange
        writePubspec(pubspecWithDio);
        File('${app.path}/lib').writeAsStringSync('a file where a folder goes');

        // Act
        final code = await run([]);

        // Assert
        expect(code, 74);
        expect(err.toString(), contains('Could not write'));
        expect(formatted, isEmpty);
      },
    );
  });
}
