import 'dart:convert';

/// Writes JSON-like values (maps, lists, strings, numbers, bools, null) as
/// block-style YAML that package:yaml reads back to the same values, in the
/// same key order.
///
/// Strings are written plain when that is unambiguous and double-quoted
/// otherwise (`"true"`, `"123"`, text with `: `, `#` or a line break).
abstract final class DevMockYaml {
  static final RegExp _plain = RegExp(r'^[A-Za-z_/][A-Za-z0-9_\-./ ]*$');

  static const Set<String> _reserved = {
    'true', 'false', 'null', 'yes', 'no', 'on', 'off', 'y', 'n', '~', //
  };

  /// [value] as a YAML document, ending with a line break.
  static String encode(Object? value) {
    final buffer = StringBuffer();
    if (value is Map && value.isNotEmpty) {
      _writeMap(buffer, value, 0);
    } else if (value is List && value.isNotEmpty) {
      _writeList(buffer, value, 0);
    } else {
      buffer.writeln(_scalar(value));
    }
    return buffer.toString();
  }

  /// [value] written as one YAML scalar (or `{}` / `[]` when empty).
  static String scalar(Object? value) => _scalar(value);

  static void _writeMap(
    StringBuffer buffer,
    Map<Object?, Object?> map,
    int indent,
  ) {
    final pad = ' ' * indent;
    for (final entry in map.entries) {
      final key = _scalar('${entry.key}');
      final value = entry.value;
      if (value is Map && value.isNotEmpty) {
        buffer.writeln('$pad$key:');
        _writeMap(buffer, value, indent + 2);
      } else if (value is List && value.isNotEmpty) {
        buffer.writeln('$pad$key:');
        _writeList(buffer, value, indent + 2);
      } else {
        buffer.writeln('$pad$key: ${_scalar(value)}');
      }
    }
  }

  static void _writeList(StringBuffer buffer, List<Object?> list, int indent) {
    final pad = ' ' * indent;
    for (final item in list) {
      if (item is Map && item.isNotEmpty) {
        // The first entry shares the dash's line.
        final nested = StringBuffer();
        _writeMap(nested, item, indent + 2);
        final text = nested.toString();
        buffer.write('$pad- ${text.substring(indent + 2)}');
      } else if (item is List && item.isNotEmpty) {
        buffer.writeln('$pad-');
        _writeList(buffer, item, indent + 2);
      } else {
        buffer.writeln('$pad- ${_scalar(item)}');
      }
    }
  }

  static String _scalar(Object? value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return '$value';
    if (value is Map) return value.isEmpty ? '{}' : jsonEncode(value);
    if (value is List) return value.isEmpty ? '[]' : jsonEncode(value);
    final text = '$value';
    if (text.isNotEmpty &&
        _plain.hasMatch(text) &&
        !text.endsWith(' ') &&
        !text.contains('  ') &&
        !_reserved.contains(text.toLowerCase())) {
      return text;
    }
    return jsonEncode(text);
  }
}
