import 'package:devscope/src/shared/debug_ring_buffer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DebugRingBuffer keeps at most its capacity and drops the oldest', () {
    test('should keep every item while under capacity', () {
      // Arrange
      final buffer = DebugRingBuffer<int>(3);

      // Act
      buffer
        ..add(1)
        ..add(2);

      // Assert
      expect(buffer.items, [1, 2]);
    });

    test('should drop the oldest item when one more is added at capacity', () {
      // Arrange
      final buffer = DebugRingBuffer<int>(3)
        ..add(1)
        ..add(2)
        ..add(3);

      // Act
      buffer.add(4);

      // Assert
      expect(buffer.items, [2, 3, 4]);
      expect(buffer.length, 3);
    });

    test('should list the newest item first', () {
      // Arrange
      final buffer = DebugRingBuffer<int>(3)
        ..add(1)
        ..add(2);

      // Act
      final newestFirst = buffer.newestFirst;

      // Assert
      expect(newestFirst, [2, 1]);
    });

    test('should empty the buffer when cleared', () {
      // Arrange
      final buffer = DebugRingBuffer<int>(3)..add(1);

      // Act
      buffer.clear();

      // Assert
      expect(buffer.isEmpty, isTrue);
    });
  });
}
