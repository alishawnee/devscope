import 'package:devscope/devscope.dart';
import 'package:devscope/src/performance/debug_image_cache_cleaner.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Talker talker;

  void configure({Future<void> Function()? clearImageCaches}) {
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    DevScope.configure(
      DevScopeConfig(talker: talker, clearImageCaches: clearImageCaches),
    );
  }

  tearDown(DevScope.reset);

  group('clearDebugImageCaches empties the image caches', () {
    test('should empty the in-memory image cache', () async {
      // Arrange
      configure();
      final image = await createTestImage();
      PaintingBinding.instance.imageCache.putIfAbsent(
        'test-image',
        () => OneFrameImageStreamCompleter(
          SynchronousFuture(ImageInfo(image: image)),
        ),
      );
      expect(PaintingBinding.instance.imageCache.currentSize, 1);

      // Act
      await clearDebugImageCaches();

      // Assert
      expect(PaintingBinding.instance.imageCache.currentSize, 0);
      expect(PaintingBinding.instance.imageCache.liveImageCount, 0);
    });

    test('should call the app image cache cleaner once', () async {
      // Arrange
      var clearCount = 0;
      configure(clearImageCaches: () async => clearCount++);

      // Act
      await clearDebugImageCaches();

      // Assert
      expect(clearCount, 1);
    });

    test('should finish without the app cleaner when none is set', () async {
      // Arrange
      configure();

      // Act
      final clearing = clearDebugImageCaches();

      // Assert
      await expectLater(clearing, completes);
      expect(talker.history, isEmpty);
    });

    test('should log a warning instead of throwing when the app cleaner '
        'fails', () async {
      // Arrange
      configure(clearImageCaches: () async => throw StateError('disk full'));

      // Act
      await clearDebugImageCaches();

      // Assert
      final warning = talker.history.single;
      expect(warning.logLevel, LogLevel.warning);
      expect(warning.message, 'Could not empty the app image caches');
      expect('${warning.exception}', contains('disk full'));
    });
  });
}
