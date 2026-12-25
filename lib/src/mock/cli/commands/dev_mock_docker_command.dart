import 'dart:io';

import 'package:devscope/src/mock/cli/commands/dev_mock_export_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_host.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_exporter.dart';
import 'package:devscope/src/mock/core/dev_mock_parser.dart';

/// `mock start` and `mock stop`: the WireMock export in Docker, through
/// `docker compose`.
final class DevMockDockerCommand extends DevMockCommand {
  /// `start` when [isStart], else `stop`.
  const DevMockDockerCommand({required this.isStart});

  /// Whether this is `start`.
  final bool isStart;

  @override
  String get name => isStart ? 'start' : 'stop';

  @override
  String get summary => isStart
      ? 'Export to WireMock and start it in Docker.'
      : 'Stop the WireMock container.';

  @override
  String get usage => isStart
      ? '''
Exports the mocks to WireMock (like `mock export wiremock`) and starts
${DevMockWireMockExporter.image} with `docker compose up -d`. Needs Docker
(Docker Desktop on a Mac); without it, use `mock serve`.

Usage: dart run devscope:mock start [options]

$devMockDirHelp
  --out <path>     The WireMock export folder
                   (default: <dir>/.generated/wiremock).
  --no-export      Start the last export as it is.
  -h, --help       Show this help.'''
      : '''
Stops the WireMock container with `docker compose down`.

Usage: dart run devscope:mock stop [options]

$devMockDirHelp
  --out <path>     The WireMock export folder
                   (default: <dir>/.generated/wiremock).
  -h, --help       Show this help.''';

  @override
  Future<int> run(DevMockCliContext context, List<String> arguments) async {
    final args = DevMockArgs.parse(
      arguments,
      flags: {if (isStart) 'no-export'},
      options: const {'dir', 'out'},
    );
    if (args.isHelp) {
      context.out.writeln(usage);
      return 0;
    }
    args.allowPositional(0);
    final dir = args.option('dir') ?? devMockDefaultDir;
    const exporter = DevMockWireMockExporter();
    final out = args.option('out') ?? exporter.defaultOut(dir);

    if (isStart && !args.flag('no-export')) {
      final code = devMockExport(context, exporter, dir: dir, out: out);
      if (code != 0) return code;
    }
    final compose = context.file('$out/docker-compose.yml');
    if (!compose.existsSync()) {
      throw DevMockCliFailure(
        'No $out/docker-compose.yml: run `dart run devscope:mock export '
        'wiremock --dir $dir` first.',
      );
    }
    await _checkDocker(context);
    final result = await context.runProcess('docker', [
      'compose',
      '-f',
      compose.path,
      // WireMock reads the stubs when it starts: a container already
      // running would go on with the ones of the last export.
      if (isStart) ...['up', '-d', '--force-recreate'] else 'down',
    ], workingDirectory: context.directory(out).path);
    final output = '${result.stdout}'.trim();
    final errors = '${result.stderr}'.trim();
    if (output.isNotEmpty) context.out.writeln(output);
    if (result.exitCode != 0) {
      if (errors.isNotEmpty) context.err.writeln(errors);
      context.err.writeln(
        '`docker compose ${isStart ? 'up' : 'down'}` failed '
        '(exit ${result.exitCode}). Is Docker running?',
      );
      return 1;
    }
    if (errors.isNotEmpty) context.out.writeln(errors);
    if (isStart) {
      final host = devMockDockerHost(_host(context, dir));
      final url = devMockLocalUrl(host, _port(context, dir));
      context.out
        ..writeln('WireMock is starting at $url')
        ..writeln('  Stubs: $url/__admin/mappings')
        ..writeln(
          '  Scenario: dart run devscope:mock scenario <id> '
          '--wiremock',
        )
        ..writeln('  Stop: dart run devscope:mock stop');
      if (!devMockIsLoopbackHost(host)) {
        context.err.writeln(
          'Warning: server.host is $host, so every device on this network '
          'can reach WireMock and its admin API (/__admin: change stubs, '
          'shut down). Use it on trusted networks only.',
        );
      }
    } else {
      context.out.writeln('WireMock stopped.');
    }
    return 0;
  }

  static Future<void> _checkDocker(DevMockCliContext context) async {
    const help =
        'Install Docker Desktop (https://www.docker.com/products/docker-'
        'desktop/) and start it, or run the mocks without Docker: '
        '`dart run devscope:mock serve`.';
    final ProcessResult result;
    try {
      result = await context.runProcess('docker', const ['compose', 'version']);
    } on ProcessException {
      throw const DevMockCliFailure('Docker is not installed. $help');
    }
    if (result.exitCode != 0) {
      throw const DevMockCliFailure(
        '`docker compose` is not available (Docker is missing, too old, or '
        'not running). $help',
      );
    }
  }

  static String _host(DevMockCliContext context, String dir) {
    final manifest = DevMockFolder(context.directory(dir)).manifestFile;
    if (manifest == null) return '127.0.0.1';
    return DevMockParser.manifest(
          manifest.readAsStringSync(),
        ).value?.server.host ??
        '127.0.0.1';
  }

  static int _port(DevMockCliContext context, String dir) {
    final manifest = DevMockFolder(context.directory(dir)).manifestFile;
    if (manifest == null) return 8080;
    return DevMockParser.manifest(
          manifest.readAsStringSync(),
        ).value?.server.port ??
        8080;
  }
}
