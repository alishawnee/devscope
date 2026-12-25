/// A dotted path into decoded JSON, as `when.body` keys and
/// `{{request.body.…}}` templates write it: `a.b[0].c`, `items[2]`, `[0].id`.
///
/// A segment is a map key or a list index. A key with a dot or bracket in it
/// is written quoted in brackets: `headers["x.y"]`.
final class DevMockJsonPath {
  DevMockJsonPath._(this.source, this.segments);

  /// Parses [source]; throws a [FormatException] saying where it is wrong.
  factory DevMockJsonPath.parse(String source) {
    final segments = <Object>[];
    var index = 0;
    final key = StringBuffer();
    var expectKey = true;

    void flushKey() {
      if (key.isNotEmpty) {
        segments.add(key.toString());
        key.clear();
      }
    }

    while (index < source.length) {
      final character = source[index];
      if (character == '.') {
        if (key.isEmpty && expectKey) {
          throw FormatException('Empty key in "$source"', source, index);
        }
        flushKey();
        expectKey = true;
        index++;
      } else if (character == '[') {
        flushKey();
        final close = source.indexOf(']', index);
        if (close < 0) {
          throw FormatException('Missing "]" in "$source"', source, index);
        }
        final inner = source.substring(index + 1, close).trim();
        if (inner.length >= 2 &&
            (inner[0] == '"' || inner[0] == "'") &&
            inner[inner.length - 1] == inner[0]) {
          segments.add(inner.substring(1, inner.length - 1));
        } else {
          final listIndex = int.tryParse(inner);
          if (listIndex == null || listIndex < 0) {
            throw FormatException(
              'A "[…]" holds a list index (0, 1, …) or a quoted key, '
              'got "$inner" in "$source"',
              source,
              index,
            );
          }
          segments.add(listIndex);
        }
        index = close + 1;
        expectKey = false;
      } else if (character == ']') {
        throw FormatException('Unexpected "]" in "$source"', source, index);
      } else {
        key.write(character);
        expectKey = false;
        index++;
      }
    }
    if (source.endsWith('.')) {
      throw FormatException('Path ends with "." in "$source"', source);
    }
    flushKey();
    return DevMockJsonPath._(source, List.unmodifiable(segments));
  }

  /// The path as written.
  final String source;

  /// Map keys ([String]) and list indexes ([int]), in order.
  final List<Object> segments;

  /// The value at this path in [root], and whether it exists (a JSON `null`
  /// exists).
  ({bool found, Object? value}) find(Object? root) {
    Object? current = root;
    for (final segment in segments) {
      if (segment is int && current is List && segment < current.length) {
        current = current[segment];
      } else if (segment is String &&
          current is Map &&
          current.containsKey(segment)) {
        current = current[segment];
      } else if (segment is int &&
          current is Map &&
          current.containsKey('$segment')) {
        current = current['$segment'];
      } else {
        return (found: false, value: null);
      }
    }
    return (found: true, value: current);
  }

  /// The path as a JSONPath expression (`$.a.b[0]`), for exporters.
  String toJsonPath() {
    final buffer = StringBuffer(r'$');
    for (final segment in segments) {
      if (segment is int) {
        buffer.write('[$segment]');
      } else if (RegExp(r'^[A-Za-z_][A-Za-z0-9_\-]*$').hasMatch('$segment')) {
        buffer.write('.$segment');
      } else {
        final key = '$segment'.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
        buffer.write("['$key']");
      }
    }
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is DevMockJsonPath && other.source == source;

  @override
  int get hashCode => source.hashCode;

  @override
  String toString() => source;
}
