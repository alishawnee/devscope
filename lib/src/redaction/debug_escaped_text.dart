import 'dart:convert';

/// [text] with the escapes of JSON and HTML that hide what the masking looks
/// for written the plain way: `\u0022` (as .NET writes a quote in a JSON
/// text) as `\"`, `\u002B` as `+`, `<\/pin>` as `</pin>`, `&lt;pin&gt;` as
/// `<pin>`. [text] itself when it holds none.
String debugWithoutHidingEscapes(String text) {
  var plain = text;
  if (plain.contains(r'\u00') || plain.contains(r'<\')) {
    plain = plain.replaceAllMapped(_jsonEscapePattern, (match) {
      final code = match.group(2);
      if (code == null) return '</';
      final character = String.fromCharCode(int.parse(code, radix: 16));
      if (character != '"' && character != r'\') return character;
      // The same depth of JSON in JSON: `\u0022` is `\"`, `\\u0022` is
      // `\\\"`.
      final slashes = match.group(1)!.length * 2 - 1;
      return '${r'\' * slashes}$character';
    });
  }
  if (plain.contains('&')) {
    plain = plain.replaceAllMapped(
      _htmlEntityPattern,
      (match) => _htmlEntities[match.group(1)!.toLowerCase()]!,
    );
  }
  return plain;
}

final RegExp _jsonEscapePattern = RegExp(
  r'(\\{1,8})u00([2-7][0-9A-Fa-f])|<\\{1,8}/',
);

/// Not `&amp;`: decoded alone, it changes nothing the masking looks for.
final RegExp _htmlEntityPattern = RegExp(
  '&(lt|gt|quot|apos|#0?34|#0?39|#0?47|#x22|#x27|#x2F);',
  caseSensitive: false,
);
const Map<String, String> _htmlEntities = {
  'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", //
  '#34': '"', '#034': '"', '#39': "'", '#039': "'", '#47': '/',
  '#047': '/', '#x22': '"', '#x27': "'", '#x2f': '/',
};

/// [text] with each percent-encoded value in it (`token%3Dabc`,
/// `%2B9647701234567`) decoded, given to [mask] and, when that changed it,
/// encoded again. The others are kept as written.
String debugMaskEncodedValues(
  String text,
  String Function(String decoded) mask,
) {
  final output = StringBuffer();
  var written = 0;
  var position = text.indexOf('%');
  while (position >= 0) {
    if (!_isEscape(text, position)) {
      position = text.indexOf('%', position + 1);
      continue;
    }
    var start = position;
    while (start > written && _isValueCharacter(text.codeUnitAt(start - 1))) {
      start--;
    }
    var end = position;
    while (end < text.length) {
      if (_isEscape(text, end)) {
        end += 3;
      } else if (_isValueCharacter(text.codeUnitAt(end))) {
        end++;
      } else {
        break;
      }
    }
    final value = text.substring(start, end);
    final hasPluses = value.contains('+');
    final decoded = _decoded(value);
    if (_mayHoldSecret.hasMatch(decoded)) {
      final masked = mask(decoded);
      if (masked != decoded) {
        final encoded = Uri.encodeComponent(masked);
        output
          ..write(text.substring(written, start))
          ..write(hasPluses ? encoded.replaceAll('%20', '+') : encoded);
        written = end;
      }
    }
    position = text.indexOf('%', end);
  }
  if (written == 0) return text;
  output.write(text.substring(written));
  return output.toString();
}

/// What a decoded value needs to be worth masking: most are words and
/// Arabic text.
final RegExp _mayHoldSecret = RegExp(
  r'[:=<@%\\&\u0660-\u0669\u06F0-\u06F9]|eyJ|APA91b|bearer\s'
  r'|(?:\d[^\d]{0,3}){7}',
  caseSensitive: false,
);

/// [value] decoded, a `+` read as a space (as in a form). A character cut in
/// its middle does not keep the rest from being read.
String _decoded(String value) {
  final bytes = <int>[];
  for (var index = 0; index < value.length; index++) {
    if (_isEscape(value, index)) {
      bytes.add(int.parse(value.substring(index + 1, index + 3), radix: 16));
      index += 2;
    } else {
      final codeUnit = value.codeUnitAt(index);
      bytes.add(codeUnit == 0x2B ? 0x20 : codeUnit);
    }
  }
  return utf8.decode(bytes, allowMalformed: true);
}

bool _isEscape(String text, int index) =>
    index + 2 < text.length &&
    text.codeUnitAt(index) == 0x25 &&
    _isHexDigit(text.codeUnitAt(index + 1)) &&
    _isHexDigit(text.codeUnitAt(index + 2));

bool _isHexDigit(int codeUnit) =>
    codeUnit >= 0x30 && codeUnit <= 0x39 ||
    codeUnit >= 0x41 && codeUnit <= 0x46 ||
    codeUnit >= 0x61 && codeUnit <= 0x66;

/// The characters an encoded value keeps as they are.
bool _isValueCharacter(int codeUnit) =>
    codeUnit >= 0x30 && codeUnit <= 0x39 ||
    codeUnit >= 0x41 && codeUnit <= 0x5A ||
    codeUnit >= 0x61 && codeUnit <= 0x7A ||
    _valueSigns.contains(codeUnit);
final Set<int> _valueSigns = "-_.!~*'()+".codeUnits.toSet();
