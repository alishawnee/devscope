import 'package:devscope/src/shared/debug_rows_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('should put each row on one line', () {
    // Arrange
    const rows = {'address': 'Karrada\r\n  Baghdad\n', 'id': '7'};

    // Act
    final text = debugRowsText(rows);

    // Assert
    expect(text, 'address: Karrada Baghdad\nid: 7');
  });
}
