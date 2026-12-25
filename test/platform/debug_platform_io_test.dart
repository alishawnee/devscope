import 'dart:io';

import 'package:devscope/src/platform/debug_platform_io.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('dev_platform_'));
  tearDown(() => folder.deleteSync(recursive: true));

  DebugTextFile fileIn(String path) =>
      DebugTextFile('crashes.json', directoryPath: () async => path);

  group('DebugTextFile on disk', () {
    test('should read null when there is no file', () async {
      // Arrange
      final file = fileIn(folder.path);

      // Act
      final text = await file.read();

      // Assert
      expect(text, isNull);
    });

    test('should read back what it wrote, in a fresh instance too', () async {
      // Arrange
      await fileIn(folder.path).write('[{"error":"boom"}]');

      // Act
      final text = await fileIn(folder.path).read();

      // Assert
      expect(text, '[{"error":"boom"}]');
      expect(
        File('${folder.path}/crashes.json').readAsStringSync(),
        '[{"error":"boom"}]',
      );
    });

    test('should replace the text on a second write', () async {
      // Arrange
      final file = fileIn(folder.path);
      await file.write('first, longer text');

      // Act
      await file.write('second');

      // Assert
      expect(await file.read(), 'second');
    });

    test('should end with the last of several changes at once', () async {
      // Arrange
      final file = fileIn(folder.path);

      // Act
      await Future.wait([
        file.write('first'),
        file.delete(),
        file.write('second'),
        file.write('last'),
      ]);

      // Assert
      expect(await file.read(), 'last');
    });

    test('should go on writing after a write that failed', () async {
      // Arrange
      var isBroken = true;
      final file = DebugTextFile(
        'crashes.json',
        directoryPath: () async =>
            isBroken ? throw StateError('no folder') : folder.path,
      );
      await expectLater(file.write('lost'), throwsStateError);

      // Act
      isBroken = false;
      await file.write('kept');

      // Assert
      expect(await file.read(), 'kept');
    });

    test('should create a missing folder when writing', () async {
      // Arrange
      final file = fileIn('${folder.path}/deep/nested');

      // Act
      await file.write('text');

      // Assert
      expect(await file.read(), 'text');
    });

    test('should delete the file, and allow deleting it twice', () async {
      // Arrange
      final file = fileIn(folder.path);
      await file.write('text');

      // Act
      await file.delete();
      await file.delete();

      // Assert
      expect(await file.read(), isNull);
      expect(File('${folder.path}/crashes.json').existsSync(), isFalse);
    });
  });

  group('DebugPlatform on a device', () {
    test('should read the real platform values', () {
      // Arrange

      // Act
      final operatingSystem = DebugPlatform.operatingSystem;

      // Assert
      expect(operatingSystem, Platform.operatingSystem);
      expect(DebugPlatform.isRunningTests, isTrue);
      expect(DebugPlatform.processorCount, greaterThan(0));
      expect(DebugPlatform.currentMemoryBytes, greaterThan(0));
      // Not compared with the current memory: on Linux the peak (getrusage,
      // counted in KB) can read a little below the current resident size.
      expect(DebugPlatform.peakMemoryBytes, greaterThan(0));
    });
  });
}
