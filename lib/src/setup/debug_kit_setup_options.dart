import 'package:devscope/src/setup/debug_kit_setup_generator.dart';

/// What `dart run devscope:setup` was asked to do, read from its
/// arguments by [DebugKitSetupOptions.parse].
sealed class DebugKitSetupRequest {
  const DebugKitSetupRequest();
}

/// `--help` or `-h`: print the usage and stop.
final class DebugKitSetupHelp extends DebugKitSetupRequest {
  const DebugKitSetupHelp();
}

/// The arguments cannot be used: print [message] and exit with [exitCode]
/// (64, a usage error).
final class DebugKitSetupUsageError extends DebugKitSetupRequest {
  const DebugKitSetupUsageError(this.message);

  final String message;

  int get exitCode => 64;
}

/// Write the setup files into [folder], replacing earlier ones when
/// [isForced].
final class DebugKitSetupOptions extends DebugKitSetupRequest {
  const DebugKitSetupOptions({required this.folder, required this.isForced});

  final String folder;
  final bool isForced;

  /// Reads the command's [arguments]: `--folder=<path>` (inside lib/,
  /// trailing slashes dropped, written with `/` only), `--force`, `--help` /
  /// `-h`.
  static DebugKitSetupRequest parse(List<String> arguments) {
    if (arguments.contains('--help') || arguments.contains('-h')) {
      return const DebugKitSetupHelp();
    }
    var folder = DebugKitSetupGenerator.defaultFolder;
    var isForced = false;
    for (final argument in arguments) {
      if (argument == '--force') {
        isForced = true;
      } else if (argument.startsWith('--folder=')) {
        folder = argument
            .substring('--folder='.length)
            .replaceAll(RegExp(r'/+$'), '');
      } else {
        return DebugKitSetupUsageError('Unknown option: $argument');
      }
    }
    // A `\` or a `:` (a Windows separator or drive) could take the path out
    // of lib/ once the platform reads it; a `#`, `?` or `%` is not valid in
    // the `package:` imports written for the folder.
    if (folder.contains(r'\') || folder.contains(':')) {
      return DebugKitSetupUsageError(
        '--folder must use / and no drive or `:` (got $folder).',
      );
    }
    if (folder.contains(RegExp('[#?%]'))) {
      return DebugKitSetupUsageError(
        '--folder must not contain #, ? or % (got $folder).',
      );
    }
    if (!DebugKitSetupGenerator.isFolderInsideLib(folder)) {
      return DebugKitSetupUsageError(
        '--folder must be a folder inside lib/ (got $folder).',
      );
    }
    return DebugKitSetupOptions(folder: folder, isForced: isForced);
  }
}
