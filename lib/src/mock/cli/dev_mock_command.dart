import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';

/// One `dart run devscope:mock <name>` command.
abstract base class DevMockCommand {
  /// A command.
  const DevMockCommand();

  /// What follows `mock` on the command line.
  String get name;

  /// One line for the command list.
  String get summary;

  /// The full `--help` text.
  String get usage;

  /// Runs the command with [arguments] (after its name); returns the exit
  /// code. Throws a `DevMockUsageException` for a bad command line (exit
  /// 64) and a [DevMockCliFailure] for a failure (exit 1).
  Future<int> run(DevMockCliContext context, List<String> arguments);
}

/// A command that failed for a reason the user can fix: printed, exit 1.
final class DevMockCliFailure implements Exception {
  /// A failure explained by [message].
  const DevMockCliFailure(this.message);

  /// What went wrong and how to fix it.
  final String message;

  @override
  String toString() => message;
}

/// The `--dir` option every command shares.
const String devMockDirHelp =
    '  --dir <path>     The mocks folder (default: mocks).';

/// The default mocks folder.
const String devMockDefaultDir = 'mocks';
