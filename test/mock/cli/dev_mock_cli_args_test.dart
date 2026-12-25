import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DevMockArgs.parse', () {
    test('should read options, flags and positional arguments', () {
      // Act
      final args = DevMockArgs.parse(
        ['bruno', '--dir=mocks', 'col', '--force', '--env', 'local'],
        flags: const {'force'},
        options: const {'dir', 'env'},
      );

      // Assert
      expect(args.positional, ['bruno', 'col']);
      expect(args.option('dir'), 'mocks');
      expect(args.option('env'), 'local');
      expect(args.flag('force'), isTrue);
      expect(args.isHelp, isFalse);
    });

    test('should read -h and --help as help', () {
      expect(DevMockArgs.parse(['-h']).isHelp, isTrue);
      expect(DevMockArgs.parse(['--help']).isHelp, isTrue);
    });

    test('should keep arguments after -- as positional', () {
      final args = DevMockArgs.parse(['--', '--not-an-option']);

      expect(args.positional, ['--not-an-option']);
    });

    test('should reject an unknown option with a suggestion', () {
      expect(
        () => DevMockArgs.parse(['--forse'], flags: const {'force'}),
        throwsA(
          isA<DevMockUsageException>().having(
            (error) => error.message,
            'message',
            contains('Did you mean --force?'),
          ),
        ),
      );
    });

    test('should reject an option without its value', () {
      expect(
        () => DevMockArgs.parse(['--dir'], options: const {'dir'}),
        throwsA(isA<DevMockUsageException>()),
      );
    });

    test('should not take the next option as a value', () {
      expect(
        () => DevMockArgs.parse(
          ['--dir', '--force'],
          flags: const {'force'},
          options: const {'dir'},
        ),
        throwsA(
          isA<DevMockUsageException>().having(
            (error) => error.message,
            'message',
            contains('--dir needs a value'),
          ),
        ),
      );
      expect(
        DevMockArgs.parse(
          ['--dir=--odd'],
          options: const {'dir'},
        ).option('dir'),
        '--odd',
      );
    });

    test('should reject a value given to a flag', () {
      expect(
        () => DevMockArgs.parse(['--force=yes'], flags: const {'force'}),
        throwsA(isA<DevMockUsageException>()),
      );
    });

    test('should check whole-number options', () {
      final args = DevMockArgs.parse(
        ['--port', 'abc'],
        options: const {'port'},
      );

      expect(
        () => args.intOption('port'),
        throwsA(isA<DevMockUsageException>()),
      );
      expect(
        DevMockArgs.parse(
          ['--port', '0'],
          options: const {'port'},
        ).intOption('port'),
        0,
      );
    });

    test('should reject extra positional arguments', () {
      final args = DevMockArgs.parse(['a', 'b']);

      expect(
        () => args.allowPositional(1),
        throwsA(isA<DevMockUsageException>()),
      );
      expect(args.require(0, 'x'), 'a');
      expect(() => args.require(2, 'x'), throwsA(isA<DevMockUsageException>()));
    });
  });
}
