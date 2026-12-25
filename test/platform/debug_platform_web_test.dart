import 'package:devscope/src/platform/debug_platform_web.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugTextFile in memory on the web', () {
    test('should read null before anything is written', () async {
      // Arrange
      final file = DebugTextFile('crashes.json');

      // Act
      final text = await file.read();

      // Assert
      expect(text, isNull);
    });

    test('should read back what it wrote, then null once deleted', () async {
      // Arrange
      final file = DebugTextFile('crashes.json');
      await file.write('first');
      await file.write('second');

      // Act
      final written = await file.read();
      await file.delete();
      final deleted = await file.read();

      // Assert
      expect(written, 'second');
      expect(deleted, isNull);
    });

    test('should keep each instance apart and ignore the folder', () async {
      // Arrange
      final first = DebugTextFile(
        'crashes.json',
        directoryPath: () async => throw StateError('never read'),
      );
      final second = DebugTextFile('crashes.json');

      // Act
      await first.write('text');

      // Assert
      expect(await first.read(), 'text');
      expect(await second.read(), isNull);
    });
  });

  group('DebugPlatform on the web', () {
    test('should give unknown values', () {
      // Arrange

      // Act
      final operatingSystem = DebugPlatform.operatingSystem;

      // Assert
      expect(operatingSystem, 'web');
      expect(DebugPlatform.operatingSystemVersion, 'unknown');
      expect(DebugPlatform.localeName, 'unknown');
      expect(DebugPlatform.dartVersion, 'unknown');
      expect(DebugPlatform.processorCount, isNull);
      expect(DebugPlatform.isRunningTests, isFalse);
      expect(DebugPlatform.currentMemoryBytes, isNull);
      expect(DebugPlatform.peakMemoryBytes, isNull);
    });
  });
}
