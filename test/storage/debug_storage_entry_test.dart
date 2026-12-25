import 'dart:typed_data';

import 'package:devscope/src/storage/debug_storage_entry.dart';
import 'package:flutter_test/flutter_test.dart';

DebugStorageEntry entryOf(String key, Object? value) =>
    DebugStorageEntry(key: key, value: value);

void main() {
  group('DebugStorageEntry masks what it shows', () {
    for (final (key, value, shown) in <(String, Object?, String)>[
      ('language', 'ar', 'ar'),
      ('launches', 12, '12'),
      ('seen_onboarding', true, 'true'),
      ('auth.token', 'abc123', '(redacted)'),
      ('flutter.accessToken', 'abc123', '(redacted)'),
      ('user/phone', '07701234567', '****4567'),
      ('note', 'call +9647701234567', 'call ****4567'),
      (
        'session',
        '{"password":"x1","id":7}',
        '{"password":"(redacted)","id":7}',
      ),
      ('tags', ['a', 'b'], '["a","b"]'),
      ('photo', Uint8List(3), '(binary, 3 bytes)'),
      (
        '7',
        {'id': 7, 'pin': '1234', 'blob': Uint8List(2)},
        '{"id":7,"pin":"(redacted)","blob":"(binary, 2 bytes)"}',
      ),
      ('nothing', null, 'null'),
      ('rate', double.nan, 'NaN'),
      ('limits', {'max': double.infinity}, '{"max":"Infinity"}'),
      ('files', [Uint8List(3)], '["(binary, 3 bytes)"]'),
    ]) {
      test('should show $key as $shown', () {
        // Assert
        expect(entryOf(key, value).shownText, shown);
      });
    }

    test('should show no value of a storage that hides them', () {
      // Arrange
      final entry = DebugStorageEntry(key: 'x', value: 'plain', isHidden: true);

      // Assert
      expect(entry.shownText, '(redacted)');
      expect(entry.searchText, isNot(contains('plain')));
      expect(entry.editableText, isEmpty);
    });
  });

  group('DebugStorageEntry keeps the type of a changed value', () {
    test('should parse a text as the type it replaces', () {
      // Assert
      expect(entryOf('a', true).parse('false'), false);
      expect(entryOf('a', 1).parse(' 42 '), 42);
      expect(entryOf('a', 1.5).parse('2.5'), 2.5);
      expect(entryOf('a', 'x').parse(' y '), ' y ');
      expect(
        entryOf('a', const ['x']).parse('["y", "z"]'),
        isA<List<String>>().having((list) => list, 'items', ['y', 'z']),
      );
    });

    test('should refuse a text of another type', () {
      // Assert
      for (final (value, text) in <(Object, String)>[
        (true, 'yes'),
        (1, '1.5'),
        (1.5, 'NaN'),
        (const ['x'], '[1]'),
        (const ['x'], 'a, b'),
      ]) {
        expect(
          () => entryOf('a', value).parse(text),
          throwsA(isA<FormatException>()),
          reason: '$value from $text',
        );
      }
    });

    test('should not empty a masked value that was left untouched', () {
      // Arrange
      final masked = entryOf('auth.token', 'abc123');
      final hidden = DebugStorageEntry(key: 'x', value: 'abc', isHidden: true);

      // Assert
      for (final entry in [masked, hidden]) {
        expect(
          () => entry.parse(entry.editableText),
          throwsA(isA<FormatException>()),
        );
        expect(entry.parse('new one'), 'new one');
      }
      expect(entryOf('note', 'x').parse(''), '');
      expect(entryOf('tags', <String>[]).isEditable, isTrue);
      expect(entryOf('tags', <dynamic>[]).isEditable, isTrue);
    });

    test('should never give a masked value back', () {
      // Arrange
      final entry = entryOf('userPhone', '07701234567');

      // Assert
      expect(entry.editableText, isEmpty);
      expect(() => entry.parse('****4567'), throwsA(isA<FormatException>()));
    });

    test('should not edit maps, models, bytes or null', () {
      // Assert
      for (final value in [
        {'a': 1},
        Uint8List(2),
        [1, 2],
        <int>[],
        DateTime(2026),
        null,
      ]) {
        expect(entryOf('a', value).isEditable, isFalse, reason: '$value');
      }
    });
  });
}
