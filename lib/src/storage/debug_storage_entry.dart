import 'dart:convert';
import 'dart:typed_data';

import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

/// One entry of a storage as the Storage tool shows it: masked, with the
/// real value kept only to change it.
class DebugStorageEntry {
  DebugStorageEntry({
    required this.key,
    required this.value,
    this.isHidden = false,
  });

  /// The key as the app wrote it; show [shownKey] instead.
  final String key;

  /// The real value; show [shownValue] instead.
  final Object? value;

  /// Whether the value is never shown (`DebugStorage.hidesValues`).
  final bool isHidden;

  static const SensitiveDataRedactor _redactor = SensitiveDataRedactor.standard;

  late final String shownKey = _redactor.redactPatterns(key);

  /// [value] masked like a field named [key].
  late final Object? shownValue = _masked();

  /// [shownValue] as text: JSON for a map or a list.
  late final String shownText = _textOf(shownValue);

  /// What a search looks in.
  late final String searchText = '$shownKey\n$shownText'.toLowerCase();

  /// The value's type, as a tester reads it.
  String get typeLabel => switch (value) {
    null => 'null',
    bool() => 'true or false',
    int() => 'whole number',
    double() => 'number',
    String() => 'text',
    Uint8List() => 'binary',
    List() => 'list',
    Map() => 'map',
    final Object other => '${other.runtimeType}',
  };

  /// Whether the tool can change the value: the types every key-value
  /// storage knows. A map or a model would come back as another type.
  bool get isEditable =>
      value is bool || value is num || value is String || _isTextList(value);

  /// Whether [shownText] hides or leaves out a part of the value, so it
  /// must not be saved in its place.
  bool get isPartlyShown =>
      isHidden ||
      holdsMask(shownText) ||
      shownText.contains(SensitiveDataRedactor.truncatedMarker);

  /// The text the value is edited as; empty when it is not shown whole.
  String get editableText => isPartlyShown ? '' : shownText;

  /// The value [text] stands for, with the type of [value]. Throws a
  /// [FormatException] that says what to enter instead.
  Object parse(String text) {
    if (holdsMask(text)) {
      throw const FormatException('Replace the masked value first');
    }
    // Save pressed on an untouched masked value would empty it.
    if (isPartlyShown && text.trim().isEmpty) {
      throw const FormatException('Enter the new value');
    }
    switch (value) {
      case bool():
        return bool.tryParse(text.trim()) ??
            (throw const FormatException('Enter true or false'));
      case int():
        return int.tryParse(text.trim()) ??
            (throw const FormatException('Enter a whole number'));
      case double():
        final number = double.tryParse(text.trim());
        if (number == null || !number.isFinite) {
          throw const FormatException('Enter a number');
        }
        return number;
      case String():
        return text;
      default:
        return _parseTextList(text);
    }
  }

  static bool holdsMask(String text) =>
      text.contains(SensitiveDataRedactor.redacted) ||
      text.contains(SensitiveDataRedactor.maskPrefix);

  static List<String> _parseTextList(String text) {
    const problem = FormatException('Enter a JSON list of texts: ["a", "b"]');
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      throw problem;
    }
    if (!_isTextList(decoded)) throw problem;
    return [for (final item in decoded! as List<Object?>) item! as String];
  }

  static bool _isTextList(Object? value) =>
      value is List<Object?> &&
      value is! TypedData &&
      value.every((item) => item is String) &&
      // An empty list of numbers must not come back as one of texts.
      (value.isNotEmpty || value is List<String> || value is! List<Object>);

  Object? _masked() {
    if (isHidden) return SensitiveDataRedactor.redacted;
    // `user.phone` and `auth/token` are read as words, like `user_phone`.
    final fieldName = key.replaceAll(_keySeparators, '_');
    final masked = _redactor.redactValue({fieldName: _encodable(value, 0)});
    return masked is Map<String, Object?> && masked.isNotEmpty
        ? masked.values.first
        : SensitiveDataRedactor.redacted;
  }

  static final RegExp _keySeparators = RegExp('[.:/]');

  /// [value] with what JSON cannot hold as text: bytes (a file, a database
  /// BLOB) are described, not listed, and `NaN` and infinity are named.
  static Object? _encodable(Object? value, int depth) => switch (value) {
    final Uint8List bytes => '(binary, ${bytes.length} bytes)',
    final double number when !number.isFinite => '$number',
    // Deeper than any real value: a map that holds itself.
    _ when depth > 32 => value,
    final Map<Object?, Object?> map => {
      for (final MapEntry(:key, value: item) in map.entries)
        key: _encodable(item, depth + 1),
    },
    final List<Object?> list => [
      for (final item in list) _encodable(item, depth + 1),
    ],
    _ => value,
  };

  static String _textOf(Object? value) => value is String
      ? value
      : jsonEncode(value, toEncodable: (item) => '$item');
}
