import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';
import 'package:devscope/src/mock/cli/dev_mock_host.dart';
import 'package:devscope/src/mock/cli/export/dev_mock_wiremock_exporter.dart';
import 'package:devscope/src/mock/core/dev_mock_parser.dart';

/// `mock scenario <id>`: switches the scenario of a running `mock serve`
/// or WireMock (`mock start`).
final class DevMockScenarioCommand extends DevMockCommand {
  /// The command.
  const DevMockScenarioCommand();

  @override
  String get name => 'scenario';

  @override
  String get summary => 'Switch the scenario of a running mock server.';

  @override
  String get usage =>
      '''
Switches the scenario of a running mock server: `mock serve` (through
/__dev/scenario) or WireMock (through /__admin/scenarios, with the states
the WireMock export lists in dev_export.json).

Usage: dart run devscope:mock scenario <id|off> [options]
       dart run devscope:mock scenario --set <id> [options]
       dart run devscope:mock scenario --off [options]
       dart run devscope:mock scenario --list [options]

  off, none        Stop the scenario (reset state); same as --off.
  --set <id>       Start the scenario <id>, even one named off or none.
  --off            Stop the scenario (reset state).
  --list           List the scenarios.
  --url <url>      The server (default: <server.host>:<server.port>).
  --admin-token <token>
                   The admin token of `mock serve --admin-token` (sent
                   as the X-Dev-Admin-Token header).
  --wiremock       The server is WireMock (else found out by asking).
$devMockDirHelp
  --out <path>     The WireMock export folder
                   (default: <dir>/.generated/wiremock).
  -h, --help       Show this help.''';

  static const Duration _timeout = Duration(seconds: 5);

  @override
  Future<int> run(DevMockCliContext context, List<String> arguments) async {
    final args = DevMockArgs.parse(
      arguments,
      flags: const {'list', 'wiremock', 'off'},
      options: const {'dir', 'url', 'out', 'set', 'admin-token'},
    );
    if (args.isHelp) {
      context.out.writeln(usage);
      return 0;
    }
    final list = args.flag('list');
    final set = args.option('set');
    final stop = args.flag('off');
    if ([list, set != null, stop].where((given) => given).length > 1) {
      throw const DevMockUsageException(
        'Pass one of --list, --set <id> and --off.',
      );
    }
    final _Choice? choice;
    if (list) {
      choice = null;
      args.allowPositional(0);
    } else if (set != null) {
      choice = (id: set, off: false);
      args.allowPositional(0);
    } else if (stop) {
      choice = (id: null, off: true);
      args.allowPositional(0);
    } else {
      final id = args.require(0, 'the scenario id (or off)');
      args.allowPositional(1);
      final off = id == 'off' || id == 'none';
      choice = (id: off ? null : id, off: off);
    }
    final token = args.headerOption('admin-token');
    final dir = args.option('dir') ?? devMockDefaultDir;
    final base = _serverUrl(args.option('url') ?? _defaultUrl(context, dir));
    final out =
        args.option('out') ?? const DevMockWireMockExporter().defaultOut(dir);
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      if (!args.flag('wiremock')) {
        final info = await _call(
          client,
          'GET',
          base.resolve('/__dev/'),
          token: token,
        );
        if (info.status == 401 && info.json is Map) {
          throw DevMockCliFailure(
            'The server wants its admin token: pass --admin-token <token> '
            '(`mock serve` printed it).',
          );
        }
        if (info.status == 200 && info.json is Map) {
          return await _dev(context, client, base, choice, token);
        }
      }
      return await _wiremock(context, client, base, choice, out);
    } on SocketException {
      throw DevMockCliFailure(
        'Nothing answers at $base. Start the mocks with `dart run '
        'devscope:mock serve` or `mock start`, or pass --url.',
      );
    } on TimeoutException {
      throw DevMockCliFailure('$base did not answer in time.');
    } on FileSystemException {
      // The export could not be read: reported with its path.
      rethrow;
    } on IOException {
      // Not HTTP, or http:// and https:// mixed up.
      throw DevMockCliFailure(
        'What answers at $base is not a mock server. Check --url: its port, '
        'and http:// or https://.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static Uri _serverUrl(String text) {
    final url = Uri.tryParse(text);
    if (url == null ||
        !(url.isScheme('http') || url.isScheme('https')) ||
        url.host.isEmpty) {
      throw DevMockUsageException(
        '--url must be a URL such as http://127.0.0.1:8080 (got $text).',
      );
    }
    return url;
  }

  static String _defaultUrl(DevMockCliContext context, String dir) {
    final manifest = DevMockFolder(context.directory(dir)).manifestFile;
    final server = manifest == null
        ? null
        : DevMockParser.manifest(manifest.readAsStringSync()).value?.server;
    return devMockLocalUrl(server?.host ?? '127.0.0.1', server?.port ?? 8080);
  }

  Future<int> _dev(
    DevMockCliContext context,
    HttpClient client,
    Uri base,
    _Choice? choice,
    String? token,
  ) async {
    if (choice == null) {
      final reply = await _call(
        client,
        'GET',
        base.resolve('/__dev/scenarios'),
        token: token,
      );
      final json = reply.json;
      final active = json is Map ? json['active'] : null;
      final scenarios = json is Map ? json['scenarios'] : null;
      if (scenarios is List) {
        for (final scenario in scenarios) {
          if (scenario is! Map) continue;
          final mark = scenario['id'] == active ? '*' : ' ';
          context.out.writeln(
            '$mark ${scenario['id']}  ${scenario['name'] ?? ''}',
          );
        }
      }
      return 0;
    }
    final (:id, :off) = choice;
    final reply = await _call(
      client,
      off ? 'DELETE' : 'POST',
      base.resolve('/__dev/scenario'),
      body: off ? null : {'scenario': id},
      token: token,
    );
    final json = reply.json;
    if (reply.status != 200) {
      final message = json is Map ? json['message'] : reply.text;
      throw DevMockCliFailure('The server refused: $message');
    }
    context.out.writeln(
      off ? 'Scenario stopped (state reset).' : 'Scenario $id is active.',
    );
    return 0;
  }

  Future<int> _wiremock(
    DevMockCliContext context,
    HttpClient client,
    Uri base,
    _Choice? choice,
    String out,
  ) async {
    final exportFile = context.file(
      '$out/${DevMockWireMockExporter.exportFile}',
    );
    if (!exportFile.existsSync()) {
      throw DevMockCliFailure(
        'No $out/${DevMockWireMockExporter.exportFile}: export the mocks '
        'with `dart run devscope:mock export wiremock` (or pass --out).',
      );
    }
    final Object? export;
    try {
      export = jsonDecode(exportFile.readAsStringSync());
    } on FormatException {
      throw DevMockCliFailure(
        '$out/${DevMockWireMockExporter.exportFile} is not valid JSON. Export '
        'the mocks again with `dart run devscope:mock export wiremock`.',
      );
    }
    final scenarios = export is Map ? export['scenarios'] : null;
    if (scenarios is! Map) {
      throw DevMockCliFailure('$out/dev_export.json has no scenarios.');
    }
    if (choice == null) {
      for (final key in scenarios.keys) {
        context.out.writeln('  $key');
      }
      return 0;
    }
    final (:id, :off) = choice;
    final states = off ? const <Object?, Object?>{} : scenarios[id];
    if (states is! Map) {
      throw DevMockUsageException(
        'No scenario "$id" in the WireMock export. Known: '
        '${scenarios.keys.join(', ')}.',
      );
    }
    final reset = await _call(
      client,
      'POST',
      base.resolve('/__admin/scenarios/reset'),
    );
    if (reset.status >= 300) {
      throw DevMockCliFailure(
        '$base is not WireMock (POST /__admin/scenarios/reset answered '
        '${reset.status}).',
      );
    }
    for (final entry in states.entries) {
      final name = Uri.encodeComponent('${entry.key}');
      final reply = await _call(
        client,
        'PUT',
        base.resolve('/__admin/scenarios/$name/state'),
        body: {'state': '${entry.value}'},
      );
      if (reply.status >= 300) {
        throw DevMockCliFailure(
          'WireMock refused the state ${entry.value} of "${entry.key}" '
          '(${reply.status}). Is the running export up to date? Run `mock '
          'start` again.',
        );
      }
    }
    context.out.writeln(
      off ? 'WireMock scenarios reset.' : 'Scenario $id is active in WireMock.',
    );
    return 0;
  }

  static Future<({int status, String text, Object? json})> _call(
    HttpClient client,
    String method,
    Uri url, {
    Object? body,
    String? token,
  }) async {
    final request = await client.openUrl(method, url).timeout(_timeout);
    if (token != null) request.headers.set('x-dev-admin-token', token);
    if (method != 'GET') request.headers.contentType = ContentType.json;
    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close().timeout(_timeout);
    final text = await const Utf8Decoder(
      allowMalformed: true,
    ).bind(response).join().timeout(_timeout);
    Object? json;
    try {
      json = text.isEmpty ? null : jsonDecode(text);
    } on FormatException {
      json = null;
    }
    return (status: response.statusCode, text: text, json: json);
  }
}

/// What `mock scenario` was asked: start [id], or stop ([off]).
typedef _Choice = ({String? id, bool off});
