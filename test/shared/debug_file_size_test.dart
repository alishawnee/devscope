import 'package:devscope/src/shared/debug_file_size.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('debugFileSizeLabel', () {
    test('should show bytes under a kilobyte', () {
      // Arrange

      // Act
      final labels = [
        debugFileSizeLabel(0),
        debugFileSizeLabel(512),
        debugFileSizeLabel(1023),
      ];

      // Assert
      expect(labels, ['0 B', '512 B', '1023 B']);
    });

    test('should show whole kilobytes under a megabyte', () {
      // Arrange

      // Act
      final labels = [
        debugFileSizeLabel(1024),
        debugFileSizeLabel(1536),
        debugFileSizeLabel(82 * 1024 + 100),
      ];

      // Assert
      expect(labels, ['1 KB', '2 KB', '82 KB']);
    });

    test('should show megabytes with one decimal', () {
      // Arrange

      // Act
      final labels = [
        debugFileSizeLabel(1024 * 1024),
        debugFileSizeLabel((1.25 * 1024 * 1024).round()),
        debugFileSizeLabel(3 * 1024 * 1024 * 1024),
      ];

      // Assert
      expect(labels, ['1.0 MB', '1.3 MB', '3072.0 MB']);
    });

    test('should show a size that rounds up to 1024 KB as 1.0 MB', () {
      // Arrange
      const justUnderAMegabyte = 1024 * 1024 - 1;

      // Act
      final labels = [
        debugFileSizeLabel(1023 * 1024),
        debugFileSizeLabel(justUnderAMegabyte),
      ];

      // Assert
      expect(labels, ['1023 KB', '1.0 MB']);
    });
  });
}
