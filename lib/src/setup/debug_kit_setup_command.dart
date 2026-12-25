import 'dart:io';

import 'package:devscope/src/setup/debug_kit_setup_generator.dart';
import 'package:devscope/src/setup/debug_kit_setup_options.dart';
import 'package:devscope/src/setup/debug_kit_setup_writer.dart';

/// Runs `dart run devscope:setup` with [arguments] in the app folder
/// [root], printing to [out] and [err]; returns the exit code (0, 64 bad
/// arguments, 65 bad pubspec, 66 no pubspec, 74 a file it cannot read or
/// write). [formatFiles] formats the Dart files written (`dart format`).
Future<int> runDebugKitSetup(
  List<String> arguments, {
  required Directory root,
  required StringSink out,
  required StringSink err,
  Future<void> Function(List<String> paths) formatFiles = _dartFormat,
}) async {
  final String folder;
  final bool isForced;
  switch (DebugKitSetupOptions.parse(arguments)) {
    case DebugKitSetupHelp():
      out.writeln(_usage);
      return 0;
    case DebugKitSetupUsageError(:final message, exitCode: final code):
      err.writeln('$message\n\n$_usage');
      return code;
    case final DebugKitSetupOptions options:
      folder = options.folder;
      isForced = options.isForced;
  }
  if (!isDebugKitSetupFolderInsideLib(root, folder)) {
    err.writeln(
      '--folder must stay inside lib/ (got $folder, which a symbolic link '
      'takes out of it).\n\n$_usage',
    );
    return 64;
  }

  final pubspecFile = debugKitSetupFile(root, 'pubspec.yaml');
  if (!pubspecFile.existsSync()) {
    err.writeln(
      'No pubspec.yaml here: run the command from the app\'s root folder.',
    );
    return 66;
  }
  final String pubspec;
  try {
    pubspec = pubspecFile.readAsStringSync();
  } on FileSystemException catch (error) {
    err.writeln('Could not read pubspec.yaml: ${error.message}');
    return _ioErrorExitCode;
  }
  final DebugKitAppLibraries libraries;
  try {
    final lockFile = debugKitSetupFile(root, 'pubspec.lock');
    libraries = DebugKitAppLibraries.fromPubspec(
      pubspec,
      pubspecLock: lockFile.existsSync() ? lockFile.readAsStringSync() : null,
    );
  } on FileSystemException catch (error) {
    err.writeln('Could not read pubspec.lock: ${error.message}');
    return _ioErrorExitCode;
  } on FormatException catch (error) {
    err.writeln('Could not read pubspec.yaml: ${error.message}');
    return 65;
  }
  if (libraries.isRiverpodVersionGuessed) {
    err.writeln(
      'Warning: the Riverpod version could not be read (run `flutter pub '
      'get` first for pubspec.lock); the Riverpod 3 observer is written. '
      'On Riverpod 2, adapt debug_provider_observer.dart.',
    );
  }
  if (!RegExp(r'^\s+devscope:', multiLine: true).hasMatch(pubspec)) {
    err.writeln(
      'Warning: pubspec.yaml does not list devscope; add it to '
      'dependencies first.',
    );
  }

  final generator = DebugKitSetupGenerator(
    libraries: libraries,
    folder: folder,
  );
  final (:written, :kept, :failure) = writeDebugKitSetupFiles(
    generator.files(),
    root: root,
    isForced: isForced,
  );

  if (failure != null) {
    for (final path in written) {
      out.writeln('  wrote $path');
    }
    err.writeln(
      'Could not write ${failure.path ?? 'a setup file'}: ${failure.message}',
    );
    return _ioErrorExitCode;
  }

  final writtenDartFiles = [
    for (final path in written)
      if (path.endsWith('.dart')) path,
  ];
  if (writtenDartFiles.isNotEmpty) {
    try {
      await formatFiles([
        for (final path in writtenDartFiles) debugKitSetupFile(root, path).path,
      ]);
    } catch (error) {
      // Formatting is a nicety; the files are valid without it.
      err.writeln(
        'Warning: the files could not be formatted ($error); run '
        '`dart format` on them.',
      );
    }
  }

  out.writeln(
    'devscope setup for ${libraries.packageName}'
    '${libraries.names.isEmpty ? '' : ' (found ${libraries.names.join(', ')})'}',
  );
  for (final path in written) {
    out.writeln('  wrote $path');
  }
  for (final path in kept) {
    out.writeln('  kept  $path (already there; --force to replace it)');
  }
  out
    ..writeln('')
    ..writeln(generator.steps().skip(2).join('\n'));
  return 0;
}

/// Runs `dart format` on [paths]; throws when it cannot run or fails.
Future<void> _dartFormat(List<String> paths) async {
  final arguments = ['format', ...paths];
  final result = await Process.run(_dartExecutable(), arguments);
  if (result.exitCode != 0) {
    throw ProcessException(
      'dart',
      arguments,
      '${result.stderr}'.trim(),
      result.exitCode,
    );
  }
}

/// The `dart` running this command (`dart run devscope:setup`), so the
/// format is the same SDK's; `dart` on the PATH otherwise.
String _dartExecutable() {
  final executable = Platform.resolvedExecutable;
  final name = executable.split(Platform.pathSeparator).last;
  return name == 'dart' || name == 'dart.exe' ? executable : 'dart';
}

/// EX_IOERR in sysexits.h, next to 65 (bad pubspec) and 66 (no pubspec).
const int _ioErrorExitCode = 74;

const String _usage =
    '''
Writes the debug kit's setup files into this app.

Usage: dart run devscope:setup [options]

  --folder=<path>  Where to write them, inside lib/
                   (default: ${DebugKitSetupGenerator.defaultFolder}).
  --force          Replace files the command wrote before.
  -h, --help       Show this help.''';
