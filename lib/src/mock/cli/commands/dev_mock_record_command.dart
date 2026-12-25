import 'dart:io';

import 'package:devscope/src/mock/cli/commands/dev_mock_import_command.dart';
import 'package:devscope/src/mock/cli/commands/dev_mock_serve_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_host.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_har_importer.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_http_forwarder.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_recorder.dart';

/// `mock record --target <url>`: a recording proxy that turns live
/// traffic into mocks.
final class DevMockRecordCommand extends DevMockCommand {
  /// The command.
  const DevMockRecordCommand();

  @override
  String get name => 'record';

  @override
  String get summary => 'Record live traffic through a proxy into mocks.';

  @override
  String get usage =>
      '''
Runs a proxy in front of a real API: point the app (or Bruno, curl…) at
it, use the flows to record, then press Ctrl-C. The calls are written as
mocks like `mock import har`: merged, deduplicated, real-looking data
replaced with fake values.

Use a TEST account: recorded answers are real until the privacy check
replaces what it recognises; review the files before committing them.

Usage: dart run devscope:mock record --target <url> [options]

  --target <url>   The real API (https://api.example.com).
  --port <port>    The proxy's port (default: 8081).
  --host <host>    The proxy's address (default: 127.0.0.1).
$devMockDirHelp
  --force          Replace existing responses of the same name.
  --keep-ids       Keep ids in paths (no {id} parameters).
  --max-body <MB>  The largest request or response body (default: 10).
  --upstream-timeout <seconds>
                   How long to wait for the real API (default: 30).
  --allow-insecure-proxy
                   Allow an http:// --target on another computer
                   (unencrypted; refused by default).
  -h, --help       Show this help.

Calls are passed on with their headers, Authorization and cookies
included; the first of each is reported.''';

  @override
  Future<int> run(DevMockCliContext context, List<String> arguments) async {
    final args = DevMockArgs.parse(
      arguments,
      flags: const {'force', 'keep-ids', 'allow-insecure-proxy'},
      options: const {
        'dir', 'target', 'port', 'host', 'max-body', 'upstream-timeout', //
      },
    );
    if (args.isHelp) {
      context.out.writeln(usage);
      return 0;
    }
    args.allowPositional(0);
    final targetText = args.option('target');
    if (targetText == null) {
      throw const DevMockUsageException(
        'Missing --target <url>: the real API to record.',
      );
    }
    final target = Uri.tryParse(targetText);
    if (target == null || !target.hasScheme || target.host.isEmpty) {
      throw DevMockUsageException(
        '--target must be a URL such as https://api.example.com '
        '(got $targetText).',
      );
    }
    if (DevMockHttpForwarder.isInsecureUrl(target) &&
        !args.flag('allow-insecure-proxy')) {
      throw DevMockUsageException(
        '--target $target is http:// to another computer: sign-in calls '
        'and their tokens would cross the network unencrypted. Use '
        'https://, or pass --allow-insecure-proxy.',
      );
    }
    final host = args.option('host') ?? '127.0.0.1';
    final port = args.intOption('port') ?? 8081;
    final dir = args.option('dir') ?? devMockDefaultDir;

    final recorder = DevMockRecorder(
      target,
      log: context.out,
      maxBodyBytes: devMockMaxBodyOption(args),
      timeout: Duration(
        seconds: args.intOption('upstream-timeout', min: 1, max: 3600) ?? 30,
      ),
    );
    final Uri address;
    try {
      address = await recorder.start(host: host, port: port);
    } on SocketException catch (error) {
      await recorder.close();
      throw DevMockCliFailure(
        'Cannot listen on $host:$port (${error.message}). Pass --port.',
      );
    }
    context.out
      ..writeln(
        'Recording: calls to $address go to $target with their headers '
        '(Authorization and cookies included).',
      )
      ..writeln('Use a test account. Ctrl-C to stop and write the mocks.');
    if (!devMockIsLoopbackHost(host)) {
      context.err.writeln(
        'Warning: listening on $host, so every device on this network can '
        'send calls through this proxy to $target, and they are recorded. '
        'It carries real sign-in traffic: use trusted networks only.',
      );
    }
    context.onServing?.call(address);
    await context.waitForStop();
    await recorder.close();

    final exchanges = recorder.exchanges;
    if (exchanges.isEmpty) {
      context.out.writeln('Nothing was recorded.');
      return 0;
    }
    context.out.writeln('Recorded ${exchanges.length} calls.');
    return devMockWriteImport(
      context,
      devMockBatchFromExchanges(
        exchanges,
        format: 'record',
        source: target.toString(),
        keepIds: args.flag('keep-ids'),
      ),
      dir: dir,
      force: args.flag('force'),
    );
  }
}
