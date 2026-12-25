import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_host.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_http_forwarder.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_server.dart';
import 'package:devscope/src/mock/core/dev_mock_parser.dart';

/// `mock serve`: the pure-Dart mock server (no Docker).
final class DevMockServeCommand extends DevMockCommand {
  /// The command.
  const DevMockServeCommand();

  @override
  String get name => 'serve';

  @override
  String get summary => 'Run a local mock server (pure Dart, hot reload).';

  @override
  String get usage =>
      '''
Runs a mock server on this computer with the same engine as the app.
It reloads when a mock file changes; calls without a mock answer 404 (or
go to `unmatched: {proxy: <url>}`). Admin API: GET /__dev/ lists it.

Usage: dart run devscope:mock serve [options]

$devMockDirHelp
  --port <port>    The port (default: server.port of dev_mocks.yaml, 8080).
  --host <host>    The address to listen on (default: server.host, or
                   127.0.0.1). 0.0.0.0 lets phones on the network call it.
  --scenario <id>  Start with this scenario.
  --poll           Check the folder every second instead of file events.
  --admin-token <token>
                   Require this token (header X-Dev-Admin-Token) on the
                   admin API /__dev/. Made up and printed when --host is
                   not this computer only.
  --allow-host <names>
                   More host names to answer (comma separated), such as
                   a tunnel's. This computer's names always work.
  --max-body <MB>  The largest request or proxied body (default: 10).
  --upstream-timeout <seconds>
                   How long the proxy waits for the real API (default: 30).
  --allow-insecure-proxy
                   Allow `unmatched: {proxy: http://…}` to another
                   computer (unencrypted; refused by default).
  -h, --help       Show this help.

Stop it with Ctrl-C.''';

  @override
  Future<int> run(DevMockCliContext context, List<String> arguments) async {
    final args = DevMockArgs.parse(
      arguments,
      flags: const {'poll', 'allow-insecure-proxy'},
      options: const {
        'dir', 'port', 'host', 'scenario', 'admin-token', 'allow-host', //
        'max-body', 'upstream-timeout',
      },
    );
    if (args.isHelp) {
      context.out.writeln(usage);
      return 0;
    }
    args.allowPositional(0);
    final dir = args.option('dir') ?? devMockDefaultDir;
    final folder = DevMockFolder(context.directory(dir));
    final manifestFile = folder.manifestFile;
    if (manifestFile == null) {
      throw DevMockCliFailure(
        'No dev_mocks.yaml in $dir/. Run `dart run devscope:mock init '
        '--dir $dir` first, or pass the right --dir.',
      );
    }
    final manifest = DevMockParser.manifest(
      manifestFile.readAsStringSync(),
    ).value;
    final port = args.intOption('port') ?? manifest?.server.port ?? 8080;
    final host = args.option('host') ?? manifest?.server.host ?? '127.0.0.1';

    final loopback = devMockIsLoopbackHost(host);
    final givenToken = args.headerOption('admin-token');
    final token = givenToken ?? (loopback ? null : devMockNewAdminToken());
    final server = DevMockServer(
      folder,
      log: context.out,
      watch: !args.flag('poll'),
      adminToken: token,
      allowedHosts: {
        for (final name in (args.option('allow-host') ?? '').split(','))
          if (name.trim().isNotEmpty) name.trim(),
      },
      maxBodyBytes: devMockMaxBodyOption(args),
      upstreamTimeout: Duration(
        seconds: args.intOption('upstream-timeout', min: 1, max: 3600) ?? 30,
      ),
      allowInsecureProxy: args.flag('allow-insecure-proxy'),
    );
    final scenario = args.option('scenario');
    if (scenario != null) {
      try {
        server.engine.activateScenario(scenario);
      } on ArgumentError catch (error) {
        await server.close();
        throw DevMockUsageException('--scenario: ${error.message}');
      }
    }
    final Uri address;
    try {
      address = await server.start(host: host, port: port);
    } on SocketException catch (error) {
      await server.close();
      throw DevMockCliFailure(
        'Cannot listen on $host:$port (${error.message}). Is another '
        'server using the port? Pass --port.',
      );
    }

    final set = server.engine.mockSet;
    final errors = set.issues.where((issue) => issue.isError).toList();
    context.out
      ..writeln(
        'Serving ${set.endpoints.length} endpoints of $dir/ at $address',
      )
      ..writeln(
        '  Admin: $address/__dev/   Mocks for the app: '
        '$address/__dev/mocks',
      );
    if (server.engine.activeScenario != null) {
      context.out.writeln('  Scenario: ${server.engine.activeScenario!.id}');
    }
    for (final issue in errors.take(10)) {
      context.err.writeln('  $issue');
    }
    if (errors.isNotEmpty) {
      context.err.writeln(
        '  ${errors.length} errors: those mocks are left out until fixed.',
      );
    }
    if (!loopback) {
      context.err.writeln(
        'Warning: listening on $host, so every device on this network can '
        'call these mocks. Use it on trusted networks only.',
      );
      for (final lan in server.lanAddresses) {
        final url = Uri(scheme: 'http', host: lan, port: address.port);
        context.out.writeln('  From a phone on this network: $url');
      }
    }
    if (token != null) {
      context.out.writeln(
        givenToken == null
            ? '  Admin token (made up for this run; send it as the '
                  'X-Dev-Admin-Token header, or pass --admin-token): $token'
            : '  The admin API needs the X-Dev-Admin-Token header.',
      );
    }
    context.out.writeln('Reloads on file changes. Ctrl-C to stop.');
    context.onServing?.call(address);
    await context.waitForStop();
    await server.close();
    context.out.writeln('Stopped.');
    return 0;
  }
}

/// A new random admin token (24 random bytes, base64url).
String devMockNewAdminToken() {
  final random = Random.secure();
  return base64Url
      .encode([for (var i = 0; i < 24; i++) random.nextInt(256)])
      .replaceAll('=', '');
}

/// The `--max-body <MB>` of [args] in bytes (default 10 MB).
int devMockMaxBodyOption(DevMockArgs args) {
  final megabytes = args.intOption('max-body', min: 1, max: 1024);
  return megabytes == null ? devMockDefaultMaxBodyBytes : megabytes << 20;
}
