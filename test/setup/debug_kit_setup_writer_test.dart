import 'dart:io';

import 'package:devscope/src/setup/debug_kit_setup_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('dev_setup_'));
  tearDown(() => root.deleteSync(recursive: true));

  String read(String path) =>
      File.fromUri(root.uri.resolve(path)).readAsStringSync();

  group('writeDebugKitSetupFiles', () {
    test('should write every file, creating its folders', () {
      // Act
      final result = writeDebugKitSetupFiles(
        {'lib/debug/a.dart': 'a', 'lib/debug/deep/b.dart': 'b'},
        root: root,
        isForced: false,
      );

      // Assert
      expect(result.written, ['lib/debug/a.dart', 'lib/debug/deep/b.dart']);
      expect(result.kept, isEmpty);
      expect(read('lib/debug/deep/b.dart'), 'b');
    });

    test('should keep a file that is already there', () {
      // Arrange
      File.fromUri(root.uri.resolve('a.dart')).writeAsStringSync('edited');

      // Act
      final result = writeDebugKitSetupFiles(
        {'a.dart': 'new', 'b.dart': 'b'},
        root: root,
        isForced: false,
      );

      // Assert
      expect(result.written, ['b.dart']);
      expect(result.kept, ['a.dart']);
      expect(read('a.dart'), 'edited');
    });

    test('should replace a file that is already there when forced', () {
      // Arrange
      File.fromUri(root.uri.resolve('a.dart')).writeAsStringSync('edited');

      // Act
      final result = writeDebugKitSetupFiles(
        {'a.dart': 'new'},
        root: root,
        isForced: true,
      );

      // Assert
      expect(result.written, ['a.dart']);
      expect(result.kept, isEmpty);
      expect(read('a.dart'), 'new');
    });

    test('should stop at a file it cannot write and list what it wrote', () {
      // Arrange
      // A file where a folder must go: its files cannot be created.
      File.fromUri(root.uri.resolve('blocked')).writeAsStringSync('');

      // Act
      final result = writeDebugKitSetupFiles(
        {'a.dart': 'a', 'blocked/b.dart': 'b'},
        root: root,
        isForced: false,
      );

      // Assert
      expect(result.written, ['a.dart']);
      expect(result.failure, isA<FileSystemException>());
    });
  });
}
