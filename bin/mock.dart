// The mocks command line of devscope:
//
//   dart run devscope:mock <command> [options]
//
// Commands: init, validate, import (bruno, postman, openapi, har,
// wiremock), record, export (wiremock, dart), serve, start, stop,
// scenario. Run it with --help for the details. It works on the app's
// mocks folder (default mocks/) and never changes the app's own code.
import 'dart:io';

import 'package:devscope/src/mock/cli/dev_mock_cli.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runDevMockCli(
    arguments,
    root: Directory.current,
    out: stdout,
    err: stderr,
  );
}
