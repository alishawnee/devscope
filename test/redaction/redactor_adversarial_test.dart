import 'dart:convert';

import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:flutter_test/flutter_test.dart';

/// A model whose `toJson` returns itself, so it never ends.
class _SelfJson {
  _SelfJson toJson() => this;
}

/// A map key whose `toString` names a secret field.
class _NamedKey {
  const _NamedKey(this.name);

  final String name;

  @override
  String toString() => name;
}

/// An object without `toJson` whose `toString` fails.
class _Unprintable {
  @override
  String toString() => throw StateError('no text');
}

/// A fake AWS access key id, built at run time so the literal never appears
/// in the source (`dart pub publish` flags it as a leaked key otherwise).
final String _fakeAwsKey = ['AKIA', 'ZZSECRETTOKEN42'].join();

/// Whether [text] holds half of a character made of two UTF-16 units.
bool _hasLoneSurrogate(String text) {
  for (var index = 0; index < text.length; index++) {
    final unit = text.codeUnitAt(index);
    if (unit >= 0xDC00 && unit <= 0xDFFF) return true;
    if (unit < 0xD800 || unit > 0xDBFF) continue;
    final next = index + 1 < text.length ? text.codeUnitAt(index + 1) : 0;
    if (next < 0xDC00 || next > 0xDFFF) return true;
    index++;
  }
  return false;
}

void main() {
  const redactor = SensitiveDataRedactor.standard;
  const megabyte = 1024 * 1024;
  const kept = SensitiveDataRedactor.keptPrefixChars;

  group('redactValue ends on structures that never end', () {
    test('should mask a map that holds itself', () {
      // Arrange
      final map = <String, Object?>{'name': 'shop'};
      map['self'] = map;

      // Act
      final masked = redactor.redactValue(map);

      // Assert
      expect(masked, containsPair('name', 'shop'));
      expect(() => jsonEncode(masked), returnsNormally);
    });

    test('should mask a list that holds itself', () {
      // Arrange
      final list = <Object?>['shop'];
      list.add(list);

      // Act
      final masked = redactor.redactValue(list);

      // Assert
      expect((masked! as List<Object?>).first, 'shop');
      expect(() => jsonEncode(masked), returnsNormally);
    });

    test('should mask a model whose toJson returns itself', () {
      // Arrange
      final body = {'model': _SelfJson()};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(() => jsonEncode(masked), returnsNormally);
    });

    test('should stop a map that holds itself twice within the budget', () {
      // Arrange: walked naively, 2^32 paths.
      final tree = <String, Object?>{};
      tree['left'] = tree;
      tree['right'] = tree;

      // Act
      final masked = redactor.redactValue(tree);

      // Assert
      final json = jsonEncode(masked);
      expect(json.length, lessThan(4 * SensitiveDataRedactor.maxTextChars));
      expect(json, contains(SensitiveDataRedactor.truncatedMarker));
    });
  });

  group('redactValue keeps huge input bounded', () {
    test('should end a list over the text budget with a count', () {
      // Arrange
      const length = 300000;
      const budget = SensitiveDataRedactor.maxTextChars;
      const marker = SensitiveDataRedactor.truncatedMarker;

      // Act
      final masked = redactor.redactValue(List.filled(length, 0));

      // Assert
      final items = masked! as List<Object?>;
      expect(items, hasLength(budget + 1));
      expect(items.last, '$marker${length - budget} more items)');
    });

    test('should drop a token the cut falls in, not keep half of it', () {
      // Arrange
      final text = '${' ' * (kept - 6)}$_fakeAwsKey ${'x' * megabyte}';

      // Act
      final masked = redactor.truncateAndMask(text);

      // Assert
      expect(masked, isNot(contains('AKIA')));
      expect(masked, endsWith(' bytes)'));
      expect(masked.length, lessThan(kept + 64));
    });

    test('should never keep half of an emoji at the cut', () {
      // Arrange
      final text = '${' ' * (kept - 1)}😀${' ' * megabyte}';

      // Act
      final masked = redactor.truncateAndMask(text);
      final maskedValue = redactor.redactValue({'note': text});

      // Assert
      expect(_hasLoneSurrogate(masked), isFalse);
      expect(_hasLoneSurrogate(jsonEncode(maskedValue)), isFalse);
    });
  });

  group('redactValue reads keys of any type', () {
    test('should name each key by its text and mask secret ones', () {
      // Arrange
      final body = <Object?, Object?>{
        1: 'one',
        null: 'nothing',
        const _NamedKey('password'): 'hunter2',
      };

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {'1': 'one', 'null': 'nothing', 'password': '(redacted)'});
    });

    test('should not throw for an object whose toString fails', () {
      // Arrange
      final body = {'item': _Unprintable()};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {'item': '(_Unprintable.toString failed)'});
    });

    test('should not throw for a key whose toString fails', () {
      // Arrange
      final body = {_Unprintable(): 'value'};

      // Act
      final masked = redactor.redactValue(body);

      // Assert
      expect(masked, {'(_Unprintable.toString failed)': 'value'});
    });
  });

  group('redactText masks broken key and value pairs whole', () {
    for (final (text, expected) in [
      ('password: "hunter2', 'password: "(redacted)'),
      (r'token="abc\', 'token="(redacted)'),
      ('secret=(((abc', 'secret=(redacted)'),
      ('PASSWORD = hunter2', 'PASSWORD = (redacted)'),
    ]) {
      test('should turn "$text" into "$expected"', () {
        // Arrange

        // Act
        final masked = redactor.redactText(text);

        // Assert
        expect(masked, expected);
      });
    }
  });
}
