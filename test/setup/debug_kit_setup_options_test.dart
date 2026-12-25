import 'package:devscope/src/setup/debug_kit_setup_generator.dart';
import 'package:devscope/src/setup/debug_kit_setup_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the setup command reads its arguments', () {
    test('should use the default folder without arguments', () {
      // Arrange
      const arguments = <String>[];

      // Act
      final request = DebugKitSetupOptions.parse(arguments);

      // Assert
      expect(
        request,
        isA<DebugKitSetupOptions>()
            .having(
              (options) => options.folder,
              'folder',
              DebugKitSetupGenerator.defaultFolder,
            )
            .having((options) => options.isForced, 'isForced', isFalse),
      );
    });

    test('should drop the trailing slashes of the folder and read --force', () {
      // Arrange
      const arguments = ['--folder=lib/debug//', '--force'];

      // Act
      final request = DebugKitSetupOptions.parse(arguments);

      // Assert
      expect(
        request,
        isA<DebugKitSetupOptions>()
            .having((options) => options.folder, 'folder', 'lib/debug')
            .having((options) => options.isForced, 'isForced', isTrue),
      );
    });

    test('should ask for the help before anything else', () {
      // Arrange
      const arguments = ['--folder=../outside', '-h'];

      // Act
      final request = DebugKitSetupOptions.parse(arguments);

      // Assert
      expect(request, isA<DebugKitSetupHelp>());
    });

    test('should refuse an unknown option with a usage error', () {
      // Arrange
      const arguments = ['--dry-run'];

      // Act
      final request = DebugKitSetupOptions.parse(arguments);

      // Assert
      expect(
        request,
        isA<DebugKitSetupUsageError>()
            .having((error) => error.message, 'message', contains('--dry-run'))
            .having((error) => error.exitCode, 'exitCode', 64),
      );
    });

    test('should refuse a folder outside lib/', () {
      // Arrange
      const arguments = ['--folder=test/debug'];

      // Act
      final request = DebugKitSetupOptions.parse(arguments);

      // Assert
      expect(request, isA<DebugKitSetupUsageError>());
    });

    for (final folder in [
      r'lib/..\..\x',
      r'C:\x',
      'lib/c:/debug',
      'lib/debug#1',
      'lib/debug?x',
      'lib/de%2Fbug',
    ]) {
      test('should refuse the folder $folder', () {
        // Arrange
        final arguments = ['--folder=$folder'];

        // Act
        final request = DebugKitSetupOptions.parse(arguments);

        // Assert
        expect(request, isA<DebugKitSetupUsageError>());
        expect((request as DebugKitSetupUsageError).exitCode, 64);
      });
    }
  });
}
