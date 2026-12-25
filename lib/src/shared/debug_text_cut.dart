/// [end], or one less when cutting [text] there would split a character in
/// two (an emoji): half of one draws as `�` and Flutter reports an error.
int debugSafeCutEnd(String text, int end) {
  if (end <= 1 || end >= text.length) return end;
  final codeUnit = text.codeUnitAt(end - 1);
  final isHighSurrogate = codeUnit >= 0xD800 && codeUnit <= 0xDBFF;
  return isHighSurrogate ? end - 1 : end;
}
