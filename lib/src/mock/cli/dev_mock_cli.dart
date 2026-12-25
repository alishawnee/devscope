import 'dart:io';

import 'package:devscope/src/mock/cli/commands/dev_mock_docker_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_export_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_import_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_init_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_record_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_scenario_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_serve_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_validate_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';
import 'package:devscope/src/mock/core/dev_mock_parser.dart';

/// Every `mock` command, in help order.
const List<DevMockCommand> devMockCommands = [
  DevMockInitCommand(),
  DevMockValidateCommand(),
  DevMockImportCommand(),
  DevMockRecordCommand(),
  DevMockExportCommand(),
  DevMockServeCommand(),
  DevMockDockerCommand(isStart: true),
  DevMockDockerCommand(isStart: false),
  DevMockScenarioCommand(),
];

/// Exit codes: 0 done, 1 validation, import or run failure, 64 bad usage.
abstract final class DevMockExitCodes {
  /// Done.
  static const int ok = 0;

  /// The mocks have errors, or the command failed.
  static const int failure = 1;

  /// The command line is wrong (EX_USAGE).
  static const int usage = 64;
}

/// Runs `dart run devscope:mock` with [arguments] in [root]; returns
/// the exit code.
Future<int> runDevMockCli(
  List<String> arguments, {
  required Directory root,
  required StringSink out,
  required StringSink err,
  DevMockProcessRunner? runProcess,
  DateTime Function()? clock,
  Future<void> Function()? waitForStop,
  void Function(Uri address)? onServing,
}) => runDevMockCommand(
  arguments,
  DevMockCliContext(
    root: root,
    out: out,
    err: err,
    runProcess: runProcess,
    clock: clock,
    waitForStop: waitForStop,
    onServing: onServing,
  ),
);

/// Runs [arguments] in [context]; returns the exit code.
Future<int> runDevMockCommand(
  List<String> arguments,
  DevMockCliContext context,
) async {
  if (arguments.isEmpty) {
    context.err.writeln(devMockUsage);
    return DevMockExitCodes.usage;
  }
  final name = arguments.first;
  if (name == '-h' || name == '--help' || name == 'help') {
    final topic = arguments.length > 1 ? _command(arguments[1]) : null;
    context.out.writeln(topic?.usage ?? devMockUsage);
    return DevMockExitCodes.ok;
  }
  final command = _command(name);
  if (command == null) {
    final suggestion = DevMockParser.suggest(name, [
      for (final command in devMockCommands) command.name,
    ]);
    context.err.writeln(
      'Unknown command "$name".'
      '${suggestion == null ? '' : ' Did you mean "$suggestion"?'}\n\n'
      '$devMockUsage',
    );
    return DevMockExitCodes.usage;
  }
  try {
    return await command.run(context, arguments.sublist(1));
  } on DevMockUsageException catch (error) {
    context.err.writeln('${error.message}\n\n${command.usage}');
    return DevMockExitCodes.usage;
  } on DevMockCliFailure catch (error) {
    context.err.writeln(error.message);
    return DevMockExitCodes.failure;
  } on FileSystemException catch (error) {
    context.err.writeln(
      'Could not read or write ${error.path ?? 'a file'}: ${error.message}',
    );
    return DevMockExitCodes.failure;
  }
}

DevMockCommand? _command(String name) {
  for (final command in devMockCommands) {
    if (command.name == name) return command;
  }
  return null;
}

/// The help of `mock` without a command.
String get devMockUsage {
  final width = devMockCommands
      .map((command) => command.name.length)
      .reduce((a, b) => a > b ? a : b);
  final lines = [
    for (final command in devMockCommands)
      '  ${command.name.padRight(width)}  ${command.summary}',
  ];
  return '''
Mocks for devscope: one folder of mock files, served in the app, by
`mock serve`, or by WireMock in Docker.

Usage: dart run devscope:mock <command> [options]

Commands:
${lines.join('\n')}

Run `dart run devscope:mock <command> --help` for a command's options.
Exit codes: 0 done, 1 errors in the mocks or a failed command, 64 bad
usage.''';
}
