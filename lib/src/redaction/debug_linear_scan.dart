// Searches a regular expression would do by reading the rest of the text
// again from every start (`{{{{{{…`, `eyJeyJeyJ…`): seconds for a long text.

/// [text] with a space for each `{{…}}` written on one line.
String debugWithoutTemplateTags(String text) {
  var open = text.indexOf('{{');
  if (open < 0) return text;
  final result = StringBuffer();
  var written = 0;
  // Each is looked for again only once passed: the text is read once.
  var close = -1;
  var lineEnd = -1;
  while (open >= 0) {
    if (close < open + 2) close = text.indexOf('}}', open + 2);
    if (close < 0) break;
    if (lineEnd < open) {
      lineEnd = text.indexOf(_lineEnd, open);
      if (lineEnd < 0) lineEnd = text.length;
    }
    if (lineEnd < close) {
      open = text.indexOf('{{', lineEnd);
      continue;
    }
    result
      ..write(text.substring(written, open))
      ..write(' ');
    written = close + 2;
    open = text.indexOf('{{', written);
  }
  return written == 0 ? text : '$result${text.substring(written)}';
}

/// Whether [text] holds the first part of a JWT (`eyJ….`), in any case.
bool debugHoldsJwtHead(String text) {
  var start = text.indexOf(_jwtStart);
  while (start >= 0) {
    final end = _endOfTokenPart(text, start + 3);
    if (end > start + 3 && text.startsWith('.', end)) return true;
    // Another start before [end] has the same end.
    start = text.indexOf(_jwtStart, end);
  }
  return false;
}

/// [text] with [replacement] for each JWT (`eyJ….….…`).
String debugReplaceJwts(String text, String replacement) {
  var start = text.indexOf('eyJ');
  if (start < 0) return text;
  final result = StringBuffer();
  var written = 0;
  while (start >= 0) {
    final headEnd = _endOfTokenPart(text, start + 3);
    var next = headEnd;
    if (headEnd > start + 3 && text.startsWith('.', headEnd)) {
      final bodyEnd = _endOfTokenPart(text, headEnd + 1);
      if (bodyEnd > headEnd + 1 && text.startsWith('.', bodyEnd)) {
        result
          ..write(text.substring(written, start))
          ..write(replacement);
        next = written = _endOfTokenPart(text, bodyEnd + 1);
      }
    }
    start = text.indexOf('eyJ', next);
  }
  return written == 0 ? text : '$result${text.substring(written)}';
}

final RegExp _jwtStart = RegExp('eyJ', caseSensitive: false);

final RegExp _lineEnd = RegExp(r'[\n\r\u2028\u2029]');

/// Where the letters, digits, `_` and `-` from [start] end.
int _endOfTokenPart(String text, int start) {
  var end = start;
  while (end < text.length) {
    final unit = text.codeUnitAt(end);
    final isPart =
        unit >= 0x61 && unit <= 0x7A ||
        unit >= 0x41 && unit <= 0x5A ||
        unit >= 0x30 && unit <= 0x39 ||
        unit == 0x5F ||
        unit == 0x2D;
    if (!isPart) break;
    end++;
  }
  return end;
}
