import 'package:devscope/src/logger/dev_console_lines.dart';
import 'package:flutter/foundation.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// The lines the default Talker keeps for the Logs tool and exports; the
/// oldest drop out first.
const int defaultTalkerHistoryItems = 5000;

/// The Talker the kit builds when the app passes none: it keeps
/// [defaultTalkerHistoryItems] lines and prints each line with `print`, in
/// logcat-safe chunks ([chunkConsoleLines]), colored except on iOS
/// ([consoleShowsColors]). Talker's own default writes to `dart:developer`'s
/// `log` on iOS, which `flutter run` never shows.
Talker buildDefaultTalker() => TalkerFlutter.init(
  settings: TalkerSettings(maxHistoryItems: defaultTalkerHistoryItems),
  logger: TalkerLogger(
    settings: TalkerLoggerSettings(
      enableColors: consoleShowsColors(defaultTargetPlatform),
    ),
    output: printConsoleLines,
  ),
);

/// Prints [message] in logcat-safe chunks.
void printConsoleLines(String message) {
  for (final consoleLine in chunkConsoleLines(message)) {
    // ignore: avoid_print
    print(consoleLine);
  }
}
