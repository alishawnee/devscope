// Writes the debug kit's setup files into the app it is run from:
//
//   dart run devscope:setup [--folder=lib/core/debug/devscope] [--force]
//
// It reads the app's pubspec.yaml to write code for the libraries the app
// uses (Riverpod, Bloc, Dio, go_router), never edits the app's own files,
// and never overwrites a file it wrote before unless --force is given.
import 'dart:io';

import 'package:devscope/src/setup/debug_kit_setup_command.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await runDebugKitSetup(
    arguments,
    root: Directory.current,
    out: stdout,
    err: stderr,
  );
}
