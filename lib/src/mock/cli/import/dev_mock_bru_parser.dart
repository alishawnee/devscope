/// A top-level block of a Bruno `.bru` file: `meta { … }`, `get { … }`,
/// `body:json { … }`, `example { … }`, or a list `vars:secret [ … ]`.
final class DevMockBruBlock {
  /// The block [name] with its [lines], outdented.
  const DevMockBruBlock(this.name, this.lines);

  /// `meta`, `get`, `headers`, `body:json`, `example`…
  final String name;

  /// The lines between the braces, without their common indentation.
  final List<String> lines;

  /// The lines as one text.
  String get text => lines.join('\n');
}

/// Reads Bruno's `.bru` files (Bru lang v2).
///
/// Only what an importer needs: top-level blocks, `key: value`
/// dictionaries (`~` disabled entries left out), `'''` multi-line values,
/// and the nested `example { … }` blocks of saved responses:
///
/// ```text
/// example {
///   name: Success
///   request: {
///     url: {{baseUrl}}/v1/login
///     method: post
///   }
///   response: {
///     headers: {
///       Content-Type: application/json
///     }
///     status: {
///       code: 200
///       text: OK
///     }
///     body: {
///       type: json
///       content: '''
///         {"ok": true}
///       '''
///     }
///   }
/// }
/// ```
abstract final class DevMockBruParser {
  static final RegExp _blockStart = RegExp(
    r'^([A-Za-z][\w:\-]*)\s*([{\[])\s*$',
  );

  /// The top-level blocks of [content], in file order.
  static List<DevMockBruBlock> blocks(String content) {
    final lines = content.replaceAll('\r\n', '\n').split('\n');
    final blocks = <DevMockBruBlock>[];
    var index = 0;
    while (index < lines.length) {
      final match = _blockStart.firstMatch(lines[index].trimRight());
      index++;
      if (match == null) continue;
      final close = match.group(2) == '{' ? '}' : ']';
      final body = <String>[];
      while (index < lines.length && lines[index].trimRight() != close) {
        body.add(lines[index]);
        index++;
      }
      index++;
      blocks.add(DevMockBruBlock(match.group(1)!, outdent(body)));
    }
    return blocks;
  }

  /// The first block named [name] in [blocks], or null.
  static DevMockBruBlock? block(List<DevMockBruBlock> blocks, String name) {
    for (final block in blocks) {
      if (block.name == name) return block;
    }
    return null;
  }

  /// [lines] without their common leading spaces; blank lines kept empty.
  static List<String> outdent(List<String> lines) {
    var indent = -1;
    for (final line in lines) {
      if (line.trim().isEmpty) continue;
      final spaces = line.length - line.trimLeft().length;
      if (indent < 0 || spaces < indent) indent = spaces;
    }
    if (indent <= 0) {
      return [for (final line in lines) line.trim().isEmpty ? '' : line];
    }
    return [
      for (final line in lines)
        line.trim().isEmpty ? '' : line.substring(indent),
    ];
  }

  /// A dictionary block (`meta`, `headers`, `params:path`, `vars`) as a
  /// map; `~` disabled entries are left out.
  static Map<String, String> dictionary(List<String> lines) {
    final values = <String, String>{};
    final nested = nest(lines);
    for (final entry in nested.entries) {
      final value = entry.value;
      if (value is String) values[entry.key] = value;
    }
    return values;
  }

  /// The values of a list block (`vars:secret [ … ]`).
  static List<String> list(List<String> lines) => [
    for (final line in lines)
      if (line.trim().isNotEmpty && !line.trim().startsWith('~'))
        line.trim().replaceAll(RegExp(r',$'), ''),
  ];

  /// Nested `key: value` lines as a map of Strings and maps.
  ///
  /// `key: {` opens a map closed by `}` at the same indentation; for keys
  /// starting `body:` (raw bodies) the inner text is kept as a String.
  /// `key: '''` starts a multi-line value closed by `'''`. Disabled (`~`)
  /// entries are left out; later keys win.
  static Map<String, Object> nest(List<String> lines) {
    final result = <String, Object>{};
    var index = 0;
    while (index < lines.length) {
      final line = lines[index];
      final trimmed = line.trim();
      index++;
      if (trimmed.isEmpty || trimmed == '}') continue;
      final indent = line.length - line.trimLeft().length;
      final (key, rest) = _split(trimmed);
      if (key == null) continue;
      final disabled = key.startsWith('~');
      final name = disabled ? key.substring(1) : key;
      if (rest == '{') {
        final inner = <String>[];
        final close = '${' ' * indent}}';
        while (index < lines.length && lines[index].trimRight() != close) {
          inner.add(lines[index]);
          index++;
        }
        index++;
        if (disabled) continue;
        result[name] = name.startsWith('body:')
            ? outdent(inner).join('\n').trim()
            : nest(outdent(inner));
      } else if (rest.startsWith("'''")) {
        final inner = <String>[];
        final opened = rest.substring(3).trim();
        if (opened.endsWith("'''") && opened.length >= 3) {
          // Opened and closed on one line.
          if (!disabled) {
            result[name] = opened.substring(0, opened.length - 3);
          }
          continue;
        }
        while (index < lines.length && !lines[index].trim().startsWith("'''")) {
          inner.add(lines[index]);
          index++;
        }
        index++;
        if (!disabled) result[name] = outdent(inner).join('\n').trim();
      } else if (!disabled) {
        result[name] = rest;
      }
    }
    return result;
  }

  /// `key: value` split at the first colon outside a quoted key; keys may
  /// hold colons when quoted (`"x:y": 1`) and in block names
  /// (`body:json: {`).
  static (String?, String) _split(String line) {
    if (line.startsWith('"') || line.startsWith('~"')) {
      final start = line.indexOf('"');
      final end = line.indexOf('"', start + 1);
      if (end < 0) return (null, '');
      final colon = line.indexOf(':', end);
      if (colon < 0) return (null, '');
      final prefix = line.substring(0, start);
      return (
        '$prefix${line.substring(start + 1, end)}',
        line.substring(colon + 1).trim(),
      );
    }
    // A colon followed by a space (or the end) ends the key, so
    // `body:json: {` is the key `body:json`.
    final match = RegExp(r':(\s|$)').firstMatch(line);
    if (match == null) return (null, '');
    return (
      line.substring(0, match.start).trim(),
      line.substring(match.end).trim(),
    );
  }
}
