import 'package:flutter/foundation.dart';

/// Android logcat cuts a single printed line at roughly 1,000 characters, so
/// long lines (HTTP bodies) are split below that.
const int consoleLineMaxLength = 800;

final RegExp _leadingAnsiColor = RegExp(r'^\x1B\[[0-9;]*m');
const String _ansiReset = '\x1B[0m';

/// [message] split into console lines no longer than [maxLength].
///
/// A line's leading ANSI color is repeated on each continuation chunk and
/// reset at the end of every chunk but the last, so colors survive the
/// split. A UTF-16 surrogate pair is never split across two chunks.
List<String> chunkConsoleLines(
  String message, {
  int maxLength = consoleLineMaxLength,
}) {
  final consoleLines = <String>[];
  for (final line in message.split('\n')) {
    if (line.length <= maxLength) {
      consoleLines.add(line);
      continue;
    }
    final colorPrefix = _leadingAnsiColor.stringMatch(line) ?? '';
    final colorReset = colorPrefix.isEmpty ? '' : _ansiReset;
    var start = 0;
    while (start < line.length) {
      var end = start + maxLength;
      if (end >= line.length) {
        end = line.length;
      } else if (_isHighSurrogate(line.codeUnitAt(end - 1))) {
        end -= 1;
      }
      final isFirstChunk = start == 0;
      final isLastChunk = end == line.length;
      consoleLines.add(
        '${isFirstChunk ? '' : colorPrefix}'
        '${line.substring(start, end)}'
        '${isLastChunk ? '' : colorReset}',
      );
      start = end;
    }
  }
  return consoleLines;
}

bool _isHighSurrogate(int codeUnit) => codeUnit >= 0xD800 && codeUnit <= 0xDBFF;

/// Whether console lines on [platform] carry ANSI colors. Not on iOS:
/// `flutter run` reads an iPhone's output from its system log, which escapes
/// the color codes instead of drawing them.
bool consoleShowsColors(TargetPlatform platform) =>
    platform != TargetPlatform.iOS;
