import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:devscope/src/bug_report/recording/debug_gif.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const width = 40;
  const height = 30;

  /// A picture of one color per pixel, by its place.
  Uint8List picture(int Function(int x, int y) colorAt) {
    final pixels = Uint8List(width * height * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final color = colorAt(x, y);
        pixels.setAll((y * width + x) * 4, [
          color >> 16 & 0xFF,
          color >> 8 & 0xFF,
          color & 0xFF,
          0xFF,
        ]);
      }
    }
    return pixels;
  }

  DebugGifFrame? encode(Uint8List pixels, {Uint8List? previous}) =>
      encodeDebugGifFrame((
        pixels: pixels,
        previous: previous,
        width: width,
        height: height,
      ));

  /// The GIF as Flutter shows it: each picture with its time.
  Future<List<({Uint8List pixels, Duration duration})>> decode(
    WidgetTester tester,
    Uint8List gif,
  ) async {
    final shown = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(gif);
      // Again and again; a single picture has nothing to repeat.
      expect(codec.repetitionCount, codec.frameCount > 1 ? -1 : 0);
      return [
        for (var index = 0; index < codec.frameCount; index++)
          await () async {
            final frame = await codec.getNextFrame();
            final bytes = await frame.image.toByteData();
            frame.image.dispose();
            return (
              pixels: Uint8List.sublistView(bytes!),
              duration: frame.duration,
            );
          }(),
      ];
    });
    return shown!;
  }

  testWidgets('should give back flat colors as they were, at their times', (
    tester,
  ) async {
    // Arrange
    final first = picture((x, y) => x < 20 ? 0xFFFFFF : 0xF9FAFB);
    final second = picture(
      (x, y) => x == 5 && y == 6 ? 0x2563EB : (x < 20 ? 0xFFFFFF : 0xF9FAFB),
    );

    // Act
    final firstFrame = encode(first)!;
    final secondFrame = encode(second, previous: first)!;
    final gif = buildDebugGif(
      width: width,
      height: height,
      frames: [
        (frame: firstFrame, at: Duration.zero),
        (frame: secondFrame, at: const Duration(milliseconds: 750)),
      ],
      end: const Duration(seconds: 2),
    );
    final shown = await decode(tester, gif);

    // Assert: only the changed pixel is kept.
    expect((secondFrame.left, secondFrame.top), (5, 6));
    expect((secondFrame.width, secondFrame.height), (1, 1));
    expect(shown, hasLength(2));
    expect(shown.first.pixels, first);
    expect(shown.last.pixels, second);
    expect(shown.first.duration, const Duration(milliseconds: 750));
    expect(shown.last.duration, const Duration(milliseconds: 1250));
  });

  testWidgets('should stay close to a picture of many colors', (tester) async {
    // Arrange
    final pixels = picture((x, y) => x * 6 << 16 | y * 8 << 8 | (x * y) % 256);

    // Act
    final gif = buildDebugGif(
      width: width,
      height: height,
      frames: [(frame: encode(pixels)!, at: Duration.zero)],
      end: const Duration(seconds: 1),
    );
    final shown = await decode(tester, gif);

    // Assert
    var difference = 0;
    for (var index = 0; index < pixels.length; index++) {
      difference += (shown.single.pixels[index] - pixels[index]).abs();
    }
    expect(difference / pixels.length, lessThan(12));
  });

  test('should make no frame of a picture that did not change', () {
    // Arrange
    final pixels = picture((x, y) => 0x123456);

    // Act
    final frame = encode(pixels, previous: Uint8List.fromList(pixels));

    // Assert
    expect(frame, isNull);
  });
}
