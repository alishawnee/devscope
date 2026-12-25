import 'dart:io';

import 'package:devscope/src/setup/debug_kit_setup_generator.dart';
import 'package:flutter_test/flutter_test.dart';

/// The example app holds the setup command's output in `lib/setup`, so
/// `flutter analyze` of the example checks the generated code against the
/// kit's real API. This test keeps that copy in step with the generator:
/// when it fails, run `dart run devscope:setup --folder=lib/setup
/// --force` in `example/`.
void main() {
  group('the example holds the setup command output', () {
    test('should match what the generator writes for the example', () {
      // Arrange
      final pubspec = File('example/pubspec.yaml').readAsStringSync();
      final lockFile = File('example/pubspec.lock');
      final generator = DebugKitSetupGenerator(
        libraries: DebugKitAppLibraries.fromPubspec(
          pubspec,
          pubspecLock: lockFile.existsSync()
              ? lockFile.readAsStringSync()
              : null,
        ),
        folder: 'lib/setup',
      );

      // Act
      final files = generator.files();

      // Assert
      // The command formats what it writes: compared without whitespace.
      String tokens(String text) => text.replaceAll(RegExp(r'\s'), '');
      for (final MapEntry(key: path, value: content) in files.entries) {
        final committed = File('example/$path');
        expect(committed.existsSync(), isTrue, reason: path);
        expect(
          tokens(committed.readAsStringSync()),
          tokens(content),
          reason: '$path is out of date',
        );
      }
    });
  });
}
