import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';

/// `mock init`: writes a starter mocks folder.
final class DevMockInitCommand extends DevMockCommand {
  /// The command.
  const DevMockInitCommand();

  @override
  String get name => 'init';

  @override
  String get summary => 'Create a mocks folder with an example endpoint.';

  @override
  String get usage =>
      '''
Creates a mocks folder: dev_mocks.yaml, endpoints/example.yaml,
scenarios/happy_path.yaml and a .gitignore for generated files.
Files already there are kept unless --force is given.

Usage: dart run devscope:mock init [options]

$devMockDirHelp
  --force          Replace files that are already there.
  -h, --help       Show this help.''';

  /// The starter files, by path in the mocks folder.
  static const Map<String, String> files = {
    'dev_mocks.yaml': manifestTemplate,
    'endpoints/example.yaml': _endpoint,
    'scenarios/happy_path.yaml': _scenario,
    '.gitignore':
        '# Written by `mock export` and `mock import`.\n'
        '.generated/\n',
  };

  /// The starter dev_mocks.yaml (also written by an import into a folder
  /// without one).
  static const String manifestTemplate = '''
# Settings of these mocks. Full reference: devscope doc/mocks_format.md
# Every value in these mocks must be FAKE: `mock validate` fails on
# real-looking phones, emails, cards and tokens (redaction: strict).
version: 1
name: My API
defaults:
  delay: {min: 100ms, max: 400ms}
  status: 200
  headers:
    Content-Type: application/json
server:
  port: 8080
  host: 127.0.0.1
  cors: true
# In the app: passthrough (calls without a mock reach the real API) or
# error (404). The mock server always answers 404, or proxies them with
# `unmatched: {proxy: https://api.example.com}`.
unmatched: passthrough
redaction: strict
# Fake values: `{{fake.phone}}` in templates; imports use them in place of
# real data.
fake:
  phone: "964-7700000001"
  name: Test User
  email: user@example.com
  token: test-token
allow: []
''';

  static const String _endpoint = '''
# One endpoint per file; sub-folders are fine (endpoints/auth/login.yaml).
id: example.health
request:
  method: GET
  path: /v1/health
responses:
  # The first response whose `when` holds answers; force one from a
  # scenario or the in-app Mocks panel.
  - name: down
    status: 503
    when:
      query: {simulate: down}
    body: {status: down}
  - name: ok
    body:
      status: up
      checkedAt: "{{now}}"
''';

  static const String _scenario = '''
name: Happy path
description: Every call succeeds.
force:
  example.health: ok
''';

  @override
  Future<int> run(DevMockCliContext context, List<String> arguments) async {
    final args = DevMockArgs.parse(
      arguments,
      flags: const {'force'},
      options: const {'dir'},
    );
    if (args.isHelp) {
      context.out.writeln(usage);
      return 0;
    }
    args.allowPositional(0);
    final dir = args.option('dir') ?? devMockDefaultDir;
    final folder = DevMockFolder(context.directory(dir));
    final force = args.flag('force');
    final written = <String>[];
    final kept = <String>[];
    for (final entry in files.entries) {
      if (!force && folder.fileAt(entry.key).existsSync()) {
        kept.add(entry.key);
        continue;
      }
      if (entry.key == 'dev_mocks.yaml' && !force && folder.hasManifest) {
        kept.add(folder.relativePathOf(folder.manifestFile!));
        continue;
      }
      folder.write(entry.key, entry.value);
      written.add(entry.key);
    }
    context.out.writeln('Mocks folder $dir/');
    for (final path in written) {
      context.out.writeln('  wrote $dir/$path');
    }
    for (final path in kept) {
      context.out.writeln(
        '  kept  $dir/$path (already there; --force to '
        'replace it)',
      );
    }
    context.out
      ..writeln()
      ..writeln('Next:')
      ..writeln('  dart run devscope:mock validate --dir $dir')
      ..writeln('  dart run devscope:mock serve --dir $dir')
      ..writeln(
        '  dart run devscope:mock import bruno <collection> '
        '--dir $dir',
      );
    return 0;
  }
}
