import 'package:devscope/src/logger/dev_console_lines.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(
    'chunkConsoleLines splits long lines so logcat does not truncate them',
    () {
      test('should keep lines that fit within the limit unchanged', () {
        // Arrange
        const message = 'first line\nsecond line';

        // Act
        final consoleLines = chunkConsoleLines(message, maxLength: 20);

        // Assert
        expect(consoleLines, ['first line', 'second line']);
      });

      test(
        'should split a long line into chunks that rejoin to the full line',
        () {
          // Arrange
          final longLine = List.filled(25, 'a').join();

          // Act
          final consoleLines = chunkConsoleLines(longLine, maxLength: 10);

          // Assert
          expect(consoleLines.map((consoleLine) => consoleLine.length), [
            10,
            10,
            5,
          ]);
          expect(consoleLines.join(), longLine);
        },
      );

      test(
        'should repeat the leading colour on continuation chunks and reset it before each break',
        () {
          // Arrange
          const colorPrefix = '\x1B[38;5;219m';
          const colorReset = '\x1B[0m';
          final coloredLine =
              '$colorPrefix${List.filled(12, 'b').join()}$colorReset';

          // Act
          final consoleLines = chunkConsoleLines(coloredLine, maxLength: 16);

          // Assert
          expect(consoleLines.first, startsWith(colorPrefix));
          expect(consoleLines.first, endsWith(colorReset));
          expect(consoleLines.last, startsWith(colorPrefix));
          expect(consoleLines.last, endsWith(colorReset));
        },
      );

      test('should not split a surrogate pair across two chunks', () {
        // Arrange
        const lineWithEmoji = 'abc😀def';

        // Act
        final consoleLines = chunkConsoleLines(lineWithEmoji, maxLength: 4);

        // Assert
        expect(consoleLines, ['abc', '😀de', 'f']);
      });
    },
  );

  group('consoleShowsColors colors the console everywhere but on iOS', () {
    test('should not color the console on iOS', () {
      // Arrange
      const platform = TargetPlatform.iOS;

      // Act
      final isColored = consoleShowsColors(platform);

      // Assert
      expect(isColored, isFalse);
    });

    test('should color the console on Android', () {
      // Arrange
      const platform = TargetPlatform.android;

      // Act
      final isColored = consoleShowsColors(platform);

      // Assert
      expect(isColored, isTrue);
    });
  });
}
