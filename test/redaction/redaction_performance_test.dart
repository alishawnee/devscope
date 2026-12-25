// Timing tests: `flutter test --tags perf` runs them on their own, and a
// slow CI can retry them.
@Tags(['perf'])
library;

import 'dart:convert';

import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const httpRedactor = DebugHttpRedactor();
  const megabyte = 1024 * 1024;
  const marker = DebugHttpRedactor.truncatedBodyMarker;

  /// A URL-safe base64 run of [length] characters ending in `=` padding:
  /// before the key length bound it was matched as one huge `key=`.
  String base64Blob(int length) =>
      '${('Ab3-_xYz9Q' * (length ~/ 10 + 1)).substring(0, length - 1)}=';

  group('masking stays linear on large inputs', () {
    const redactor = SensitiveDataRedactor.standard;

    test('should mask four times the base64 text in about four times', () {
      // Arrange
      final small = base64Blob(megabyte ~/ 8);
      final large = base64Blob(megabyte ~/ 2);

      // Act
      final smallTime = _fastestMicroseconds(() => redactor.redactText(small));
      final largeTime = _fastestMicroseconds(() => redactor.redactText(large));

      // Assert
      // Linear is about 4 times; the quadratic key match was 16 and more.
      expect(largeTime, lessThan(smallTime * 10 + 20000));
    });

    for (final (name, run) in [
      ('colons', ':'),
      ('digits', 'a.1'),
      ('indexes', '.1'),
      ('underscores', 'a._'),
    ]) {
      test('should read a name of many $name in linear time', () {
        // Arrange
        String key(int count) => '${run * count}x';
        final small = {key(5000): 'value'};
        final large = {key(20000): 'value'};

        // Act
        final smallTime = _fastestMicroseconds(
          () => redactor.redactValue(small),
        );
        final largeTime = _fastestMicroseconds(
          () => redactor.redactValue(large),
        );

        // Assert
        expect(largeTime, lessThan(smallTime * 10 + 20000));
      });
    }

    for (final (name, piece) in [
      ('encoded values', 'token%3Dabc+'),
      ('percent signs', '%'),
      ('JSON escapes', r'\u0022pin\u0022:'),
      ('links encoded over', '%252525'),
    ]) {
      test('should mask a text of many $name in linear time', () {
        // Arrange
        final small = piece * 2000;
        final large = piece * 8000;

        // Act
        final smallTime = _fastestMicroseconds(
          () => redactor.redactText(small),
        );
        final largeTime = _fastestMicroseconds(
          () => redactor.redactText(large),
        );

        // Assert
        expect(largeTime, lessThan(smallTime * 10 + 20000));
      });
    }

    test('should mask a long pasted description in linear time', () {
      // Arrange
      const piece = 'a-b "x: <c> d= %4 {';

      // Act
      final smallTime = _fastestMicroseconds(
        () => redactor.redactProse(piece * 1000),
      );
      final largeTime = _fastestMicroseconds(
        () => redactor.redactProse(piece * 4000),
      );

      // Assert
      expect(largeTime, lessThan(smallTime * 10 + 20000));
    });

    test('should walk four times the items in about four times', () {
      // Arrange
      List<Object> items(int count) => [
        for (var index = 0; index < count; index++)
          {'id': index, 'name': 'Item $index', 'pin': '1234'},
      ];
      final small = items(2000);
      final large = items(8000);

      // Act
      final smallTime = _fastestMicroseconds(() => redactor.redactValue(small));
      final largeTime = _fastestMicroseconds(() => redactor.redactValue(large));

      // Assert
      expect(largeTime, lessThan(smallTime * 10 + 20000));
      expect(redactor.redactValue(large), hasLength(8000));
    });
  });

  group('a large body is not masked whole', () {
    test('should keep a masked prefix of a 1 MB base64 body', () {
      // Arrange
      final body = base64Blob(megabyte);

      // Act
      final masked = httpRedactor.redactBody(body);

      // Assert
      expect(masked, endsWith('$marker$megabyte bytes)'));
      expect(DebugHttpRedactor.isDescribedOnly(masked), isTrue);
    });

    test('should keep a masked prefix of a 1 MB JSON text body', () {
      // Arrange
      final body = jsonEncode({
        'items': [
          for (var index = 0; index < 20000; index++)
            {'id': index, 'name': 'Item $index', 'pin': '1234'},
        ],
      });

      // Act
      final masked = httpRedactor.redactBody(body);

      // Assert
      expect(body.length, greaterThan(megabyte ~/ 2));
      expect(DebugHttpRedactor.isDescribedOnly(masked), isTrue);
    });

    test('should cut a 1 MB base64 value in a decoded map', () {
      // Arrange
      final body = {'document': base64Blob(megabyte), 'pin': '1234'};

      // Act
      final masked = SensitiveDataRedactor.standard.redactValue(body) as Map;

      // Assert
      expect(masked['pin'], SensitiveDataRedactor.redacted);
      expect(masked['document'], endsWith('$marker$megabyte bytes)'));
    });
  });

  group('a decoded body keeps a bounded masked copy', () {
    test('should cut a huge string inside a map to its masked start', () {
      // Arrange
      final body = {
        'note': 'password=hunter2 ${'a' * DebugHttpRedactor.maxBodyChars}',
        'pin': '1234',
      };

      // Act
      final masked = httpRedactor.redactBody(body) as Map;

      // Assert
      final note = masked['note'] as String;
      expect(note, startsWith('password=(redacted) '));
      expect(note, isNot(contains('hunter2')));
      expect(note.length, lessThan(DebugHttpRedactor.keptPrefixChars + 100));
      expect(masked['pin'], SensitiveDataRedactor.redacted);
      expect(DebugHttpRedactor.isDescribedOnly(masked), isTrue);
    });

    test('should cut a huge string inside a list', () {
      // Arrange
      final body = ['short', base64Blob(megabyte)];

      // Act
      final masked = httpRedactor.redactBody(body) as List;

      // Assert
      expect(masked.first, 'short');
      expect(masked.last, endsWith('$marker$megabyte bytes)'));
    });

    test('should keep about 256K characters of a long list in all', () {
      // Arrange
      final body = {
        'items': [
          for (var index = 0; index < 20000; index++)
            {'id': index, 'name': 'Item $index', 'pin': '1234'},
        ],
      };

      // Act
      final masked = httpRedactor.redactBody(body) as Map;

      // Assert
      final items = masked['items'] as List;
      expect(items.length, lessThan(20000));
      expect(items.last, matches(RegExp(r'^… \(truncated, \d+ more items\)$')));
      expect((items.first as Map)['pin'], SensitiveDataRedactor.redacted);
      expect(DebugHttpRedactor.isDescribedOnly(masked), isTrue);
    });

    test('should say how many fields of a long map it left out', () {
      // Arrange
      final body = {
        for (var index = 0; index < 100; index++) 'field$index': 'v' * 4000,
      };

      // Act
      final masked = httpRedactor.redactor.redactValue(body) as Map;

      // Assert
      expect(masked.length, lessThan(100));
      expect(
        masked[SensitiveDataRedactor.truncatedFieldsKey],
        matches(RegExp(r'^… \(truncated, \d+ more fields\)$')),
      );
    });

    test('should keep a decoded body under the limit whole', () {
      // Arrange
      final body = {
        'items': [for (var index = 0; index < 100; index++) 'Item $index'],
      };

      // Act
      final masked = httpRedactor.redactBody(body);

      // Assert
      expect(masked, body);
      expect(DebugHttpRedactor.isDescribedOnly(masked), isFalse);
    });
  });

  group('a body over the limit keeps only a masked prefix', () {
    test('should mask the kept prefix and say how long the body was', () {
      // Arrange
      const secrets = 'password=hunter2&card=4111111111111111&';
      final body = '$secrets${'a' * DebugHttpRedactor.maxBodyChars}';
      final keptLimit = DebugHttpRedactor.keptPrefixChars + 100;

      // Act
      final masked = httpRedactor.redactBody(body) as String;

      // Assert
      expect(masked, startsWith('password=(redacted)&card=****1111&'));
      expect(masked, isNot(contains('hunter2')));
      expect(masked, endsWith('$marker${body.length} bytes)'));
      expect(masked.length, lessThan(keptLimit));
    });

    test('should drop the token the cut falls in', () {
      // Arrange
      const token = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.c2lnbmF0dXJl';
      final padding = 'b' * DebugHttpRedactor.maxBodyChars;
      final body = '${'x ' * 2040}$token $padding';

      // Act
      final masked = httpRedactor.redactBody(body) as String;

      // Assert
      expect(masked, isNot(contains('eyJ')));
      expect(masked, startsWith('x x '));
    });

    test('should keep the start of a body that is one long token', () {
      // Arrange
      final body = 'A' * (DebugHttpRedactor.maxBodyChars + 1);

      // Act
      final masked = httpRedactor.redactBody(body) as String;

      // Assert
      expect(masked, startsWith('AAAA'));
      expect(masked.length, greaterThan(DebugHttpRedactor.keptPrefixChars - 1));
    });

    test('should not cut a character made of two code units in half', () {
      // Arrange
      const emoji = '\u{1F600}';
      final kept = 'x' * (DebugHttpRedactor.keptPrefixChars - 1);
      final body = '$kept$emoji${'y' * DebugHttpRedactor.maxBodyChars}';

      // Act
      final masked = httpRedactor.redactBody(body) as String;

      // Assert
      expect(masked, startsWith('$kept$marker'));
    });

    test('should count the body in UTF-8 bytes', () {
      // Arrange
      final body = '${'é' * DebugHttpRedactor.maxBodyChars}x';
      final byteCount = utf8.encode(body).length;

      // Act
      final masked = httpRedactor.redactBody(body) as String;

      // Assert
      expect(masked, endsWith('$marker$byteCount bytes)'));
    });

    test('should leave a body under the limit whole', () {
      // Arrange
      final body = jsonEncode({'pin': '1234', 'note': 'a' * 1000});

      // Act
      final masked = httpRedactor.redactBody(body);

      // Assert
      expect(masked, {
        'pin': SensitiveDataRedactor.redacted,
        'note': 'a' * 1000,
      });
      expect(DebugHttpRedactor.isDescribedOnly(masked), isFalse);
    });
  });
}

/// The fastest of three runs of [run], after a warm-up run, in
/// microseconds: the one the machine's other work disturbed least.
int _fastestMicroseconds(void Function() run) {
  run();
  var fastest = -1;
  for (var attempt = 0; attempt < 3; attempt++) {
    final stopwatch = Stopwatch()..start();
    run();
    final elapsed = stopwatch.elapsedMicroseconds;
    if (fastest < 0 || elapsed < fastest) fastest = elapsed;
  }
  return fastest;
}
