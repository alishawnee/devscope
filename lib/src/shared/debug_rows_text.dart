/// [rows] as `key: value` lines for the clipboard. A value of several lines
/// (an address) is put on one, so each line stays one row.
String debugRowsText(Map<String, String> rows) => [
  for (final MapEntry(:key, :value) in rows.entries)
    '$key: ${value.trim().replaceAll(_lineBreakPattern, ' ')}',
].join('\n');

final RegExp _lineBreakPattern = RegExp(r'\s*[\r\n]+\s*');
