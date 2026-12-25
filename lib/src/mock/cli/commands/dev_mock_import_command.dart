import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_bruno_importer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_har_importer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_import_model.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_import_writer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_openapi_importer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_postman_importer.dart';
import 'package:devscope/src/mock/cli/import/dev_mock_wiremock_importer.dart';

/// `mock import <format> <source>`: turns a Bruno collection, Postman
/// collection, OpenAPI document, HAR file or WireMock stubs into mocks.
final class DevMockImportCommand extends DevMockCommand {
  /// The command.
  const DevMockImportCommand();

  @override
  String get name => 'import';

  @override
  String get summary =>
      'Import Bruno, Postman, OpenAPI, HAR or WireMock into the mocks.';

  @override
  String get usage =>
      '''
Imports endpoints and saved responses into the mocks folder.

Usage: dart run devscope:mock import <format> <source> [options]

Formats:
  bruno <collection-folder>  Requests with saved examples; by default only
                             folders named like "00 API reference".
  postman <collection.json>  Collection v2.1 requests with saved responses.
  openapi <file.yaml|json>   OpenAPI 3.x operations, from examples (or a
                             value built from the schema).
  har <file.har>             Recorded calls (a browser's or the kit's
                             network export).
  wiremock <folder|file>     Stub mappings: a folder with mappings/ and
                             __files/, or a mappings JSON file.

Options:
$devMockDirHelp
  --force          Replace existing responses of the same name.
  --folder <name>  bruno, postman: only requests under this folder.
  --all            bruno: every request, not only reference folders.
  --env <name>     bruno: environments/<name>.bru variables;
                   postman: an environment export file.
  --host <host>    har: only calls to this host (or host:port).
  --keep-ids       har: keep ids in paths (no {id} parameters).
  -h, --help       Show this help.

Existing files are merged, never overwritten (unless --force); duplicate
responses are left out; real-looking personal data is replaced with the
`fake:` values of dev_mocks.yaml (each replacement is listed, never the
real value); auth headers and cookies are left out. Exit 1 when the
mocks have errors afterwards.''';

  @override
  Future<int> run(DevMockCliContext context, List<String> arguments) async {
    final args = DevMockArgs.parse(
      arguments,
      flags: const {'force', 'all', 'keep-ids'},
      options: const {'dir', 'folder', 'env', 'host'},
    );
    if (args.isHelp) {
      context.out.writeln(usage);
      return 0;
    }
    final format = args.require(
      0,
      'the format: bruno, postman, openapi, har or '
      'wiremock',
    );
    final source = args.require(1, 'the $format file or folder to import');
    args.allowPositional(2);
    void only(String option, Set<String> formats) {
      if ((args.option(option) != null || args.flag(option)) &&
          !formats.contains(format)) {
        throw DevMockUsageException(
          '--$option is for ${formats.join(' and ')} imports only.',
        );
      }
    }

    only('folder', {'bruno', 'postman'});
    only('all', {'bruno'});
    only('env', {'bruno', 'postman'});
    only('host', {'har'});
    only('keep-ids', {'har'});

    final DevMockImportBatch batch;
    try {
      batch = switch (format) {
        'bruno' => DevMockBrunoImporter(
          context.directory(source),
          folder: args.option('folder'),
          all: args.flag('all'),
          environment: args.option('env'),
        ).read(),
        'postman' => DevMockPostmanImporter(
          context.file(source),
          environmentFile: args.option('env') == null
              ? null
              : context.file(args.option('env')!),
          folder: args.option('folder'),
        ).read(),
        'openapi' => DevMockOpenApiImporter(context.file(source)).read(),
        'har' => DevMockHarImporter(
          context.file(source),
          host: args.option('host'),
          keepIds: args.flag('keep-ids'),
        ).read(),
        'wiremock' => DevMockWireMockImporter(context.resolve(source)).read(),
        _ => throw DevMockUsageException(
          'Unknown format "$format". Use bruno, postman, openapi, har or '
          'wiremock.',
        ),
      };
    } on DevMockImportException catch (error) {
      throw DevMockCliFailure(error.message);
    }
    final dir = args.option('dir') ?? devMockDefaultDir;
    return devMockWriteImport(
      context,
      batch,
      dir: dir,
      force: args.flag('force'),
    );
  }
}

/// Writes [batch] into the mocks folder [dir], prints and saves the
/// summary, then validates the folder: 1 when it has errors.
int devMockWriteImport(
  DevMockCliContext context,
  DevMockImportBatch batch, {
  required String dir,
  required bool force,
}) {
  final folder = DevMockFolder(context.directory(dir));
  if (batch.endpoints.isEmpty) {
    context.err.writeln('Nothing to import from ${batch.source}.');
    for (final note in batch.notes) {
      context.err.writeln('  $note');
    }
    return 1;
  }
  final report = DevMockImportWriter(
    folder: folder,
    force: force,
    now: context.clock(),
  ).write(batch);
  final lines = report.lines(dir: dir, format: batch.format);
  for (final line in lines) {
    context.out.writeln(line);
  }
  final summary = '.generated/import_${batch.format}.txt';
  folder.write(
    summary,
    '${['Source: ${batch.source}', ...lines].join('\n')}\n',
  );
  context.out.writeln('Summary saved to $dir/$summary.');

  final set = folder.load(privacyCheck: devMockCliPrivacyCheck());
  final errors = set.issues.where((issue) => issue.isError).toList();
  if (errors.isEmpty) {
    context.out.writeln(
      'The mocks are valid: ${set.endpoints.length} endpoints.',
    );
    return 0;
  }
  context.err.writeln('The mocks have ${errors.length} errors to fix:');
  for (final issue in errors) {
    context.err.writeln('  $issue');
  }
  return 1;
}
