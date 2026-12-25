import 'package:devscope/src/mock/core/dev_mock_parser.dart';

/// A command line that cannot be run: exit code 64 with [message].
final class DevMockUsageException implements Exception {
  /// A usage error explained by [message].
  const DevMockUsageException(this.message);

  /// What is wrong and how to fix it.
  final String message;

  @override
  String toString() => message;
}

/// The arguments of one `mock` command, parsed by hand (no args package):
/// `--name value`, `--name=value`, flags, `-h`/`--help`, and `--` before
/// positional arguments that start with `-`.
final class DevMockArgs {
  DevMockArgs._(this.positional, this._options, this._flags);

  /// Parses [arguments], accepting the [flags] (no value) and [options]
  /// (one value each) named without their `--`.
  ///
  /// Throws a [DevMockUsageException] for an unknown option, a flag given
  /// a value, or an option without one. An option's value never starts
  /// with `--` (`--dir --force` is a missing value, not a folder named
  /// `--force`); write `--dir=--odd` for such a value.
  factory DevMockArgs.parse(
    List<String> arguments, {
    Set<String> flags = const {},
    Set<String> options = const {},
  }) {
    final positional = <String>[];
    final values = <String, String>{};
    final setFlags = <String>{};
    var index = 0;
    while (index < arguments.length) {
      final argument = arguments[index++];
      if (argument == '--') {
        positional.addAll(arguments.skip(index));
        break;
      }
      if (argument == '-h' || argument == '--help') {
        setFlags.add('help');
        continue;
      }
      if (!argument.startsWith('--') || argument.length == 2) {
        if (argument.startsWith('-') && argument.length > 1) {
          throw DevMockUsageException(
            'Unknown option $argument. Options are written --name.',
          );
        }
        positional.add(argument);
        continue;
      }
      final equals = argument.indexOf('=');
      final name = argument.substring(2, equals < 0 ? null : equals);
      final inline = equals < 0 ? null : argument.substring(equals + 1);
      if (flags.contains(name)) {
        if (inline != null) {
          throw DevMockUsageException('--$name takes no value.');
        }
        setFlags.add(name);
      } else if (options.contains(name)) {
        var value = inline;
        if (value == null &&
            index < arguments.length &&
            !arguments[index].startsWith('--')) {
          value = arguments[index++];
        }
        if (value == null || value.isEmpty) {
          throw DevMockUsageException(
            '--$name needs a value: --$name <value>.',
          );
        }
        values[name] = value;
      } else {
        final suggestion = DevMockParser.suggest(name, {...flags, ...options});
        throw DevMockUsageException(
          'Unknown option --$name.'
          '${suggestion == null ? '' : ' Did you mean --$suggestion?'}',
        );
      }
    }
    return DevMockArgs._(positional, values, setFlags);
  }

  /// The arguments that are not options, in order.
  final List<String> positional;

  final Map<String, String> _options;
  final Set<String> _flags;

  /// Whether `-h` or `--help` was given.
  bool get isHelp => _flags.contains('help');

  /// Whether the flag `--[name]` was given.
  bool flag(String name) => _flags.contains(name);

  /// The value of `--[name]`, or null.
  String? option(String name) => _options[name];

  /// The value of `--name`, sent as an HTTP header: ASCII text without
  /// blanks.
  String? headerOption(String name) {
    final text = _options[name];
    if (text != null && !RegExp(r'^[\x21-\x7E]+$').hasMatch(text)) {
      throw DevMockUsageException(
        '--$name is sent as an HTTP header: use English letters, digits and '
        'signs, without spaces.',
      );
    }
    return text;
  }

  /// The value of `--[name]` as an int in [min]..[max], or null when not
  /// given; throws a [DevMockUsageException] for another value.
  int? intOption(String name, {int min = 0, int max = 65535}) {
    final text = _options[name];
    if (text == null) return null;
    final value = int.tryParse(text);
    if (value == null || value < min || value > max) {
      throw DevMockUsageException(
        '--$name must be a whole number from $min to $max (got $text).',
      );
    }
    return value;
  }

  /// The positional argument at [index], or throws a usage error naming
  /// [what] is missing.
  String require(int index, String what) {
    if (index < positional.length) return positional[index];
    throw DevMockUsageException('Missing $what.');
  }

  /// Throws a usage error when more than [count] positional arguments were
  /// given.
  void allowPositional(int count) {
    if (positional.length > count) {
      throw DevMockUsageException('Unexpected argument ${positional[count]}.');
    }
  }
}
