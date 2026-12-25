import 'dart:math';

import 'package:devscope/src/redaction/debug_linear_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // What the searches stand for, as slow on a long text as it is short.
  final templateTag = RegExp(r'\{\{.*?\}\}');
  final jwtHead = RegExp(r'eyJ[A-Za-z0-9_-]+\.', caseSensitive: false);
  final jwt = RegExp(r'eyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]*');

  test('should find what the patterns find in 20000 mixed texts', () {
    // Arrange
    final random = Random(3);
    const parts = [
      '{', '{{', '}}', '}', '\n', '\r', '\u2028', 'a', '.', '-', '_', ' ', //
      'eyJ', 'EYj', 'eyJa.b.c', 'ط', '4', 'x.', '..',
    ];

    for (var i = 0; i < 20000; i++) {
      final text = [
        for (var j = random.nextInt(14); j >= 0; j--)
          parts[random.nextInt(parts.length)],
      ].join();

      // Act
      final untagged = debugWithoutTemplateTags(text);
      final holdsHead = debugHoldsJwtHead(text);
      final replaced = debugReplaceJwts(text, 'T');

      // Assert
      expect(untagged, text.replaceAll(templateTag, ' '), reason: text);
      expect(holdsHead, jwtHead.hasMatch(text), reason: text);
      expect(replaced, text.replaceAll(jwt, 'T'), reason: text);
    }
  });

  test('should read a long text once', () {
    // Arrange
    final watch = Stopwatch()..start();

    // Act
    for (final text in [
      '{' * 200000,
      '{{\n' * 70000,
      '{{a}} ' * 40000,
      'eyJa' * 50000,
      'eyJa.' * 40000,
    ]) {
      debugWithoutTemplateTags('$text}}');
      debugHoldsJwtHead(text);
      debugReplaceJwts('$text.a', 'T');
    }

    // Assert: milliseconds; minutes when read again from each start.
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });
}
