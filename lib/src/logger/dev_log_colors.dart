import 'dart:ui' show Color;

import 'package:devscope/src/logger/dev_http_log_tags.dart';
import 'package:devscope/src/logger/dev_log_level.dart';
import 'package:devscope/src/logger/dev_log_record.dart';
import 'package:flutter/foundation.dart';
import 'package:talker_flutter/talker_flutter.dart' show AnsiPen, TalkerKey;

/// One log color: [argb] for the Logs tool, and [ansi] for the console.
///
/// ```dart
/// DevLogColor.purple
/// const DevLogColor(0xFF00BFA5)              // the console takes the nearest
///                                           // of its 256 colors
/// const DevLogColor(0xFF00BFA5, ansi: '\x1B[36m') // or the code you give
/// ```
@immutable
final class DevLogColor {
  /// A color from its ARGB value, `0xAARRGGBB`.
  ///
  /// [ansi], when given, is the escape code the console prints the label
  /// with, such as `'\x1B[36m'`; by default, the nearest of the 256 xterm
  /// colors.
  const DevLogColor(this.argb, {this._ansi});

  /// A color from its red, green and blue, each 0 to 255.
  const DevLogColor.rgb(int red, int green, int blue, {this._ansi})
    : assert(red >= 0 && red <= 255),
      assert(green >= 0 && green <= 255),
      assert(blue >= 0 && blue <= 255),
      argb =
          0xFF000000 |
          ((red & 0xFF) << 16) |
          ((green & 0xFF) << 8) |
          (blue & 0xFF);

  /// The same color as a Flutter [color], such as `Colors.teal`.
  DevLogColor.fromColor(Color color, {this._ansi}) : argb = color.toARGB32();

  static const DevLogColor red = DevLogColor(0xFFEF5350, ansi: '\x1B[31m');
  static const DevLogColor darkRed = DevLogColor(
    0xFFC62828,
    ansi: '\x1B[1;31m',
  );
  static const DevLogColor orange = DevLogColor(
    0xFFEF6C00,
    ansi: '\x1B[38;5;208m',
  );
  static const DevLogColor yellow = DevLogColor(0xFFFFCA28, ansi: '\x1B[33m');
  static const DevLogColor green = DevLogColor(0xFF26FF3C, ansi: '\x1B[32m');
  static const DevLogColor teal = DevLogColor(
    0xFF1DE9B6,
    ansi: '\x1B[38;5;43m',
  );
  static const DevLogColor cyan = DevLogColor(0xFF63FAFE, ansi: '\x1B[36m');
  static const DevLogColor blue = DevLogColor(0xFF42A5F5, ansi: '\x1B[34m');
  static const DevLogColor purple = DevLogColor(
    0xFFAF5FFF,
    ansi: '\x1B[38;5;135m',
  );
  static const DevLogColor pink = DevLogColor(
    0xFFF602C1,
    ansi: '\x1B[38;5;219m',
  );
  static const DevLogColor gray = DevLogColor(0xFF9E9E9E, ansi: '\x1B[90m');
  static const DevLogColor lightGray = DevLogColor(
    0xFFBDBDBD,
    ansi: '\x1B[37m',
  );
  static const DevLogColor white = DevLogColor(0xFFFFFFFF, ansi: '\x1B[97m');

  /// The color's ARGB value, `0xAARRGGBB`.
  final int argb;

  final String? _ansi;

  /// The color for the Logs tool.
  Color get color => Color(argb);

  /// The escape code the console prints the label with.
  String get ansi => _ansi ?? '\x1B[38;5;${xterm256}m';

  /// The nearest of the 256 xterm colors: the 6×6×6 cube, or the gray ramp
  /// for a gray.
  int get xterm256 {
    final red = (argb >> 16) & 0xFF;
    final green = (argb >> 8) & 0xFF;
    final blue = argb & 0xFF;
    if (red == green && green == blue) {
      if (red < 8) return 16;
      if (red > 248) return 231;
      return 232 + ((red - 8) * 24 / 247).round().clamp(0, 23);
    }
    int level(int channel) =>
        channel < 48 ? 0 : (channel < 115 ? 1 : ((channel - 35) ~/ 40));
    return 16 + 36 * level(red) + 6 * level(green) + level(blue);
  }

  /// The color as a Talker console pen.
  AnsiPen get pen => AnsiPen()..xterm(xterm256);

  @override
  bool operator ==(Object other) =>
      other is DevLogColor && other.argb == argb && other._ansi == _ansi;

  @override
  int get hashCode => Object.hash(argb, _ansi);

  @override
  String toString() =>
      'DevLogColor(0x${argb.toRadixString(16).padLeft(8, '0').toUpperCase()})';
}

/// The colors of the log lines, in the Logs tool and the console; set them
/// with `DevLoggerConfig.colors`.
///
/// ```dart
/// DevLoggerConfig(
///   colors: DevLogColors(
///     levels: {DevLogLevel.info: DevLogColor.teal},
///     tags: {
///       'payments': DevLogColor.green,     // and payments.card, payments.*
///       'auth': DevLogColor.purple,
///       DevHttpLogTags.request: DevLogColor.blue,
///     },
///     talkerKeys: {TalkerKey.route: DevLogColor.yellow},
///   ),
/// )
/// ```
///
/// Every map adds to or replaces [standard]'s colors; what it does not name
/// keeps its standard color.
@immutable
final class DevLogColors {
  /// Colors on top of the standard ones.
  ///
  /// [levelColorsFrom]: from this level up, a line keeps its level's color
  /// even when [tags] names its tag, so warnings and errors stand out;
  /// null lets a tag color win at every level.
  const DevLogColors({
    this.levels = const {},
    this.tags = const {},
    this.talkerKeys = const {},
    this.levelColorsFrom = DevLogLevel.warning,
  });

  /// The kit's colors, as Talker's: info blue in the panel (cyan in the
  /// console), warnings orange, errors red, HTTP requests pink and
  /// responses green.
  static const DevLogColors standard = DevLogColors();

  /// The color of each level, on top of [standardLevelColors].
  final Map<DevLogLevel, DevLogColor> levels;

  /// The color of each tag and the tags below it: `payments` colors
  /// `payments.card` too, not `paymentsx`. The longest matching tag wins.
  ///
  /// The tags of [DevHttpLogTags] take their color at every level, whatever
  /// [levelColorsFrom] says; [standardHttpColors] by default.
  final Map<String, DevLogColor> tags;

  /// The color of Talker lines by their key ([TalkerKey], or your own),
  /// for the lines the app writes to Talker itself (Bloc and Riverpod
  /// observers, routes, `talker.info`): in the Logs tool, and in the console
  /// of the kit's Talker.
  final Map<String, DevLogColor> talkerKeys;

  /// From this level up a line keeps its level's color over its tag's.
  final DevLogLevel? levelColorsFrom;

  /// The standard color of each level.
  static const Map<DevLogLevel, DevLogColor> standardLevelColors = {
    DevLogLevel.verbose: DevLogColor(0xFFBDBDBD, ansi: '\x1B[90m'),
    DevLogLevel.debug: DevLogColor(0xFF9E9E9E, ansi: '\x1B[37m'),
    DevLogLevel.info: DevLogColor(0xFF42A5F5, ansi: '\x1B[36m'),
    DevLogLevel.warning: DevLogColor(0xFFEF6C00, ansi: '\x1B[33m'),
    DevLogLevel.error: DevLogColor(0xFFEF5350, ansi: '\x1B[31m'),
    DevLogLevel.critical: DevLogColor(0xFFC62828, ansi: '\x1B[1;31m'),
  };

  /// The standard color of each [DevHttpLogTags] tag, as Talker's.
  static const Map<String, DevLogColor> standardHttpColors = {
    DevHttpLogTags.request: DevLogColor(0xFFF602C1, ansi: '\x1B[38;5;219m'),
    DevHttpLogTags.response: DevLogColor(0xFF26FF3C, ansi: '\x1B[38;5;46m'),
    DevHttpLogTags.error: DevLogColor(0xFFEF5350, ansi: '\x1B[31m'),
  };

  /// The Talker key of each [DevHttpLogTags] tag.
  static const Map<String, String> httpTalkerKeys = {
    DevHttpLogTags.request: TalkerKey.httpRequest,
    DevHttpLogTags.response: TalkerKey.httpResponse,
    DevHttpLogTags.error: TalkerKey.httpError,
  };

  /// The prefix of the Talker key a line takes when its tag's color
  /// colors it: `dev.tag.payments`.
  static const String tagKeyPrefix = 'dev.tag.';

  /// The color of [level].
  DevLogColor colorOfLevel(DevLogLevel level) =>
      levels[level] ?? standardLevelColors[level]!;

  /// The color of an HTTP tag of [DevHttpLogTags]; null for another tag.
  DevLogColor? colorOfHttpTag(String tag) {
    if (!httpTalkerKeys.containsKey(tag)) return null;
    return tags[tag] ?? standardHttpColors[tag];
  }

  /// The longest tag of [tags] that matches [tag]; null when none does.
  /// The [DevHttpLogTags] tags are left out: [colorOfHttpTag] colors them.
  String? matchingTag(String tag) {
    if (tag.isEmpty) return null;
    String? best;
    for (final colored in tags.keys) {
      if (httpTalkerKeys.containsKey(colored)) continue;
      final matches = tag == colored || tag.startsWith('$colored.');
      if (matches && (best == null || colored.length > best.length)) {
        best = colored;
      }
    }
    return best;
  }

  /// The tag whose color colors [record], or null when its level's color
  /// does (a tag no color names, or a level from [levelColorsFrom] up).
  String? coloringTag(DevLogRecord record) {
    final from = levelColorsFrom;
    if (from != null && record.level.index >= from.index) return null;
    return matchingTag(record.tag);
  }

  /// The color of [record]: its HTTP tag's, else its tag's (below
  /// [levelColorsFrom]), else its level's.
  DevLogColor colorOf(DevLogRecord record) {
    final http = colorOfHttpTag(record.tag);
    if (http != null) return http;
    final tag = coloringTag(record);
    if (tag != null) return tags[tag]!;
    return colorOfLevel(record.level);
  }

  /// The colors of the Logs tool, by Talker key: the levels, the HTTP tags,
  /// the app's tags (`dev.tag.<tag>`) and [talkerKeys].
  Map<String, Color> get logsToolColors => {
    for (final level in DevLogLevel.values)
      levelTalkerKey(level): colorOfLevel(level).color,
    for (final entry in httpTalkerKeys.entries)
      entry.value: colorOfHttpTag(entry.key)!.color,
    for (final entry in tags.entries)
      if (!httpTalkerKeys.containsKey(entry.key))
        '$tagKeyPrefix${entry.key}': entry.value.color,
    for (final entry in talkerKeys.entries) entry.key: entry.value.color,
  };

  /// The console pens a Talker's `TalkerSettings.colors` needs for these
  /// colors, by Talker key: the levels and the [DevHttpLogTags] tags the app
  /// recolors, and [talkerKeys]. Talker prints a line with the pen of its
  /// key before the line's own pen, so a recolored level or HTTP tag only
  /// reaches the console through its key.
  Map<String, AnsiPen> get talkerKeyPens => {
    for (final entry in levels.entries)
      levelTalkerKey(entry.key): entry.value.pen,
    for (final entry in tags.entries)
      ?httpTalkerKeys[entry.key]: entry.value.pen,
    for (final entry in talkerKeys.entries) entry.key: entry.value.pen,
  };

  /// The Talker key of [level].
  static String levelTalkerKey(DevLogLevel level) => switch (level) {
    DevLogLevel.verbose => TalkerKey.verbose,
    DevLogLevel.debug => TalkerKey.debug,
    DevLogLevel.info => TalkerKey.info,
    DevLogLevel.warning => TalkerKey.warning,
    DevLogLevel.error => TalkerKey.error,
    DevLogLevel.critical => TalkerKey.critical,
  };

  @override
  bool operator ==(Object other) =>
      other is DevLogColors &&
      mapEquals(other.levels, levels) &&
      mapEquals(other.tags, tags) &&
      mapEquals(other.talkerKeys, talkerKeys) &&
      other.levelColorsFrom == levelColorsFrom;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      levels.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(
      tags.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(
      talkerKeys.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    levelColorsFrom,
  );
}
