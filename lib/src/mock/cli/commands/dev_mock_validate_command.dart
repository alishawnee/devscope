import 'dart:convert';

import 'package:devscope/src/mock/cli/dev_mock_cli_args.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/dev_mock_command.dart';
import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';

/// `mock validate`: checks a mocks folder; exit 1 on errors (for CI).
final class DevMockValidateCommand extends DevMockCommand {
  /// The command.
  const DevMockValidateCommand();

  @override
  String get name => 'validate';

  @override
  String get summary => 'Check the mocks; exit 1 on errors (for CI).';

  @override
  String get usage =>
      '''
Checks every mock file: format, templates, scenarios, and real-looking
personal data. Prints each issue with its file, line and fix; exits 1
when any is an error, 0 otherwise (warnings do not fail).

Usage: dart run devscope:mock validate [options]

$devMockDirHelp
  --json           Print the result as JSON (for tools).
  -h, --help       Show this help.''';

  @override
  Future<int> run(DevMockCliContext context, List<String> arguments) async {
    final args = DevMockArgs.parse(
      arguments,
      flags: const {'json'},
      options: const {'dir'},
    );
    if (args.isHelp) {
      context.out.writeln(usage);
      return 0;
    }
    args.allowPositional(0);
    final dir = args.option('dir') ?? devMockDefaultDir;
    final folder = DevMockFolder(context.directory(dir));
    final asJson = args.flag('json');

    if (!folder.hasManifest) {
      final message =
          'No dev_mocks.yaml in $dir/. Run `dart run devscope:mock init '
          '--dir $dir` first, or pass the right --dir.';
      if (asJson) {
        context.out.writeln(
          const JsonEncoder.withIndent('  ').convert({
            'ok': false,
            'dir': dir,
            'errors': 1,
            'warnings': 0,
            'issues': [
              DevMockIssue.error(DevMockSet.manifestFile, '', message).toJson(),
            ],
          }),
        );
      } else {
        context.err.writeln(message);
      }
      return 1;
    }

    final set = folder.load(privacyCheck: devMockCliPrivacyCheck());
    final errors = set.issues.where((issue) => issue.isError).length;
    final warnings = set.issues
        .where((issue) => issue.severity == DevMockIssueSeverity.warning)
        .length;
    if (asJson) {
      context.out.writeln(
        const JsonEncoder.withIndent('  ').convert({
          'ok': errors == 0,
          'dir': dir,
          'endpoints': set.endpoints.length,
          'scenarios': set.scenarios.length,
          'errors': errors,
          'warnings': warnings,
          'issues': [for (final issue in set.issues) issue.toJson()],
        }),
      );
    } else {
      for (final issue in set.issues) {
        (issue.isError ? context.err : context.out).writeln(issue);
      }
      context.out.writeln(
        '$dir/: ${set.endpoints.length} endpoints, '
        '${set.scenarios.length} scenarios, $errors errors, '
        '$warnings warnings.',
      );
    }
    return errors == 0 ? 0 : 1;
  }
}
