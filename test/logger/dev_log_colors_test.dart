import 'dart:ui' show Color;

import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:talker_flutter/talker_flutter.dart' show AnsiPen, TalkerKey;

/// Configures the kit with a quiet Talker and returns it.
Talker _configureKit({DevLoggerConfig? logger}) {
  final talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
  DevScope.configure(DevScopeConfig(talker: talker, logger: logger));
  return talker;
}

/// Captures what `debugPrint` prints until the test ends.
List<String?> _capturePrints() {
  final printed = <String?>[];
  final original = debugPrint;
  debugPrint = (message, {wrapWidth}) => printed.add(message);
  addTearDown(() => debugPrint = original);
  return printed;
}

/// Prints [log]'s line through a colored console sink with [colors] and
/// returns it.
String? _printWith(DevLogColors colors, void Function() log) {
  final printed = _capturePrints();
  DevLogger.configure(
    DevLoggerConfig(sinks: [DevConsoleSink(usesColors: true, colors: colors)]),
  );
  log();
  return printed.single;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DebugKitRuntime.isEnabledOverride = null;
    DevScope.reset();
  });

  group('DevLogColor', () {
    test('should build the same value from rgb and from argb', () {
      // Arrange
      const fromRgb = DevLogColor.rgb(0x12, 0x34, 0x56);

      // Act
      const fromArgb = DevLogColor(0xFF123456);

      // Assert
      expect(fromRgb, fromArgb);
      expect(fromRgb.color.toARGB32(), 0xFF123456);
    });

    test('should take a Flutter color', () {
      // Arrange
      final color = DevLogColor.fromColor(const Color(0xFF009688));

      // Act
      final argb = color.argb;

      // Assert
      expect(argb, 0xFF009688);
    });

    test('should print the code given, else the nearest xterm color', () {
      // Arrange
      const given = DevLogColor(0xFF00FF00, ansi: '\x1B[32m');
      const nearest = DevLogColor(0xFF00FF00);

      // Act
      final codes = (given.ansi, nearest.ansi);

      // Assert
      expect(codes.$1, '\x1B[32m');
      expect(codes.$2, '\x1B[38;5;46m');
    });

    test('should take a gray from the gray ramp', () {
      // Arrange
      const colors = [
        DevLogColor(0xFF000000),
        DevLogColor(0xFF808080),
        DevLogColor(0xFFFFFFFF),
      ];

      // Act
      final indexes = colors.map((color) => color.xterm256).toList();

      // Assert
      expect(indexes, [16, 244, 231]);
    });
  });

  group('DevLogColors in the console', () {
    test('should keep the standard colors by default', () {
      // Arrange
      final printed = _printWith(
        DevLogColors.standard,
        () => const DevLogger('payments').warning('Slow'),
      );

      // Act
      final label = printed!.split(' ').first;

      // Assert
      expect(label, '\x1B[33m[WARNING]\x1B[0m');
    });

    test('should color a level the app names', () {
      // Arrange
      const colors = DevLogColors(levels: {DevLogLevel.info: DevLogColor.teal});

      // Act
      final printed = _printWith(colors, () => DevLogger.root.info('Hi'));

      // Assert
      expect(printed, startsWith('${DevLogColor.teal.ansi}[INFO]'));
    });

    test('should color a tag and the tags below it', () {
      // Arrange
      const colors = DevLogColors(tags: {'payments': DevLogColor.green});

      // Act
      final printed = _printWith(
        colors,
        () => const DevLogger('payments.card').info('Card added'),
      );

      // Assert
      expect(printed, startsWith('${DevLogColor.green.ansi}[INFO]'));
    });

    test('should not color a tag that only starts like it', () {
      // Arrange
      const colors = DevLogColors(tags: {'payments': DevLogColor.green});

      // Act
      final printed = _printWith(
        colors,
        () => const DevLogger('paymentsx').info('Other'),
      );

      // Assert
      expect(printed, startsWith('\x1B[36m[INFO]'));
    });

    test('should prefer the longest matching tag', () {
      // Arrange
      const colors = DevLogColors(
        tags: {
          'payments': DevLogColor.green,
          'payments.card': DevLogColor.pink,
        },
      );

      // Act
      final printed = _printWith(
        colors,
        () => const DevLogger('payments.card.add').info('Card added'),
      );

      // Assert
      expect(printed, startsWith('${DevLogColor.pink.ansi}[INFO]'));
    });

    test('should keep the level color of a warning or an error', () {
      // Arrange
      const colors = DevLogColors(tags: {'payments': DevLogColor.green});

      // Act
      final printed = _printWith(
        colors,
        () => const DevLogger('payments').error('Failed'),
      );

      // Assert
      expect(printed, startsWith('\x1B[31m[ERROR]'));
    });

    test('should let the tag win at every level when asked', () {
      // Arrange
      const colors = DevLogColors(
        tags: {'payments': DevLogColor.green},
        levelColorsFrom: null,
      );

      // Act
      final printed = _printWith(
        colors,
        () => const DevLogger('payments').error('Failed'),
      );

      // Assert
      expect(printed, startsWith('${DevLogColor.green.ansi}[ERROR]'));
    });

    test('should recolor an HTTP tag at every level', () {
      // Arrange
      const colors = DevLogColors(
        tags: {DevHttpLogTags.error: DevLogColor.purple},
      );

      // Act
      final printed = _printWith(
        colors,
        () => const DevLogger(DevHttpLogTags.error).error('POST /v1 500'),
      );

      // Assert
      expect(printed, startsWith('${DevLogColor.purple.ansi}[ERROR]'));
    });

    test('should take the logger colors when the sink has none', () {
      // Arrange
      final printed = _capturePrints();
      DevLogger.configure(
        const DevLoggerConfig(
          sinks: [DevConsoleSink(usesColors: true)],
          colors: DevLogColors(tags: {'auth': DevLogColor.purple}),
        ),
      );

      // Act
      const DevLogger('auth').info('Signed in');

      // Assert
      expect(printed.single, startsWith('${DevLogColor.purple.ansi}[INFO]'));
    });
  });

  group('DevLogColors in the Logs tool', () {
    test('should keep Talker keys and pens by default', () {
      // Arrange
      final talker = _configureKit();

      // Act
      const DevLogger('payments').info('Card added');

      // Assert
      final line = talker.history.single;
      expect(line.key, TalkerKey.info);
      expect(_codeOf(line.pen), _codeOf(AnsiPen()..blue()));
    });

    test('should give a colored tag its own key and pen', () {
      // Arrange
      final talker = _configureKit(
        logger: const DevLoggerConfig(
          colors: DevLogColors(tags: {'payments': DevLogColor.green}),
        ),
      );

      // Act
      const DevLogger('payments.card').info('Card added');

      // Assert
      final line = talker.history.single;
      expect(line.key, 'dev.tag.payments');
      expect(line.title, 'payments.card');
      expect(line.pen, isNotNull);
    });

    test('should keep the HTTP key of a recolored HTTP error', () {
      // Arrange
      final talker = _configureKit(
        logger: const DevLoggerConfig(
          colors: DevLogColors(
            tags: {DevHttpLogTags.error: DevLogColor.purple},
          ),
        ),
      );

      // Act
      const DevLogger(DevHttpLogTags.error).error('POST /v1 500');

      // Assert
      final line = talker.history.single;
      expect(line.key, TalkerKey.httpError);
      expect(line.pen, isNotNull);
    });

    test('should list every color the Logs tool needs', () {
      // Arrange
      const colors = DevLogColors(
        levels: {DevLogLevel.info: DevLogColor.teal},
        tags: {'payments': DevLogColor.green},
        talkerKeys: {TalkerKey.route: DevLogColor.yellow},
      );

      // Act
      final logsColors = colors.logsToolColors;

      // Assert
      expect(logsColors[TalkerKey.info], DevLogColor.teal.color);
      expect(logsColors[TalkerKey.error], const Color(0xFFEF5350));
      expect(logsColors[TalkerKey.httpRequest], const Color(0xFFF602C1));
      expect(logsColors['dev.tag.payments'], DevLogColor.green.color);
      expect(logsColors[TalkerKey.route], DevLogColor.yellow.color);
    });

    test('should print a recolored level in its color in the console', () {
      // Arrange
      final talker = _configureKit(
        logger: const DevLoggerConfig(
          colors: DevLogColors(levels: {DevLogLevel.info: DevLogColor.teal}),
        ),
      );

      // Act
      const DevLogger('payments').info('Card added');

      // Assert
      expect(_codeOf(talker.history.single.pen), _codeOf(DevLogColor.teal.pen));
    });

    test('should print a recolored HTTP tag in its color in the console', () {
      // Arrange
      final talker = _configureKit(
        logger: const DevLoggerConfig(
          colors: DevLogColors(
            tags: {DevHttpLogTags.request: DevLogColor.blue},
          ),
        ),
      );

      // Act
      const DevLogger(DevHttpLogTags.request).info('POST /v1/orders');

      // Assert
      final line = talker.history.single;
      expect(line.key, TalkerKey.httpRequest);
      expect(_codeOf(line.pen), _codeOf(DevLogColor.blue.pen));
    });

    test('should put Talker pens back when the colors are standard again', () {
      // Arrange
      final talker = _configureKit(
        logger: const DevLoggerConfig(
          colors: DevLogColors(levels: {DevLogLevel.info: DevLogColor.teal}),
        ),
      );
      DevLogger.configure(const DevLoggerConfig());

      // Act
      const DevLogger('payments').info('Card added');

      // Assert
      expect(_codeOf(talker.history.single.pen), _codeOf(AnsiPen()..blue()));
    });

    test('should drop a Talker key pen once the colors no longer name it', () {
      // Arrange
      const key = 'dev.test.dropped-key';
      final talker = _configureKit(
        logger: const DevLoggerConfig(
          colors: DevLogColors(talkerKeys: {key: DevLogColor.yellow}),
        ),
      );

      // Act
      DevLogger.configure(const DevLoggerConfig());

      // Assert
      expect(talker.settings.colors[key], isNull);
    });

    test('should give the kit Talker the pens of its Talker keys', () {
      // Arrange
      const key = 'dev.test.custom-key';

      // Act
      final talker = _configureKit(
        logger: const DevLoggerConfig(
          colors: DevLogColors(talkerKeys: {key: DevLogColor.yellow}),
        ),
      );

      // Assert
      expect(talker.settings.colors[key], isNotNull);
    });
  });
}

/// The escape codes [pen] writes around a text, to compare two pens.
String? _codeOf(AnsiPen? pen) => pen?.call('text');
