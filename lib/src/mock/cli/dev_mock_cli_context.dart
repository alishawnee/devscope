import 'dart:io';

import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_paths.dart';
import 'package:devscope/src/mock/core/dev_mock_privacy_check.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';

export 'package:devscope/src/mock/core/dev_mock_paths.dart'
    show devMockSafeRelativePath;

/// Runs a program: `docker compose up -d` for `mock start`. Tests pass a
/// fake.
typedef DevMockProcessRunner =
    Future<ProcessResult> Function(
      String executable,
      List<String> arguments, {
      String? workingDirectory,
    });

/// Where a `mock` command runs and what it may use: the folder it was run
/// in, its output, and the outside world (processes, the clock, Ctrl-C),
/// so every command can be tested in memory.
final class DevMockCliContext {
  /// A context for [root], printing to [out] and [err].
  ///
  /// [runProcess] defaults to [Process.run], [clock] to [DateTime.now],
  /// and [waitForStop] (how `serve` and `record` wait to be stopped) to
  /// Ctrl-C.
  DevMockCliContext({
    required this.root,
    required this.out,
    required this.err,
    DevMockProcessRunner? runProcess,
    DateTime Function()? clock,
    Future<void> Function()? waitForStop,
    this.onServing,
  }) : runProcess = runProcess ?? _runProcess,
       clock = clock ?? DateTime.now,
       waitForStop = waitForStop ?? _waitForCtrlC;

  /// The folder the command was run in (the app's root).
  final Directory root;

  /// Normal output.
  final StringSink out;

  /// Errors and warnings.
  final StringSink err;

  /// Runs programs (docker).
  final DevMockProcessRunner runProcess;

  /// The time, for generated headers and summaries.
  final DateTime Function() clock;

  /// Completes when a long-running command (`serve`, `record`) must stop.
  final Future<void> Function() waitForStop;

  /// Called with the address a long-running command listens on, once it
  /// is listening (tests use it to find port 0's real port).
  final void Function(Uri address)? onServing;

  /// [path] resolved against [root] (absolute paths are kept).
  Directory directory(String path) => Directory(resolve(path));

  /// [path] resolved against [root] (absolute paths are kept).
  File file(String path) => File(resolve(path));

  /// [path] made absolute against [root].
  String resolve(String path) {
    if (_isAbsolute(path)) return path;
    final base = root.path.endsWith(Platform.pathSeparator)
        ? root.path
        : '${root.path}${Platform.pathSeparator}';
    return '$base$path';
  }

  static bool _isAbsolute(String path) =>
      path.startsWith('/') ||
      path.startsWith(r'\') ||
      RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path);

  static Future<ProcessResult> _runProcess(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) => Process.run(executable, arguments, workingDirectory: workingDirectory);

  static Future<void> _waitForCtrlC() =>
      ProcessSignal.sigint.watch().first.then((_) {});
}

/// The privacy check the CLI uses: the redactor's rules plus local mobile
/// formats (`07…`, `964 7…`), which the in-app default leaves out.
DevMockPrivacyCheck devMockCliPrivacyCheck() => DevMockPrivacyCheck(
  extraPhonePatterns: [SensitiveDataRedactor.iraqiMobilePattern],
);

/// A mocks folder on disk (`mocks/`): reads its files for [DevMockSet.load]
/// and writes files into it.
class DevMockFolder {
  /// The folder at [directory].
  DevMockFolder(this.directory);

  /// The folder.
  final Directory directory;

  /// Whether the folder has a dev_mocks.yaml (or .yml/.json).
  bool get hasManifest => manifestFile != null;

  /// The settings file, or null.
  File? get manifestFile {
    for (final name in DevMockSet.manifestFileNames) {
      final file = fileAt(name);
      if (file.existsSync()) return file;
    }
    return null;
  }

  /// The file at [relativePath] (with `/` or `\`) in the folder.
  ///
  /// Throws a [FileSystemException] for a path that is absolute or leaves
  /// the folder (`..`), on every platform.
  File fileAt(String relativePath) {
    final safe = devMockSafeRelativePath(relativePath);
    if (safe == null) {
      throw FileSystemException(
        'The path must stay inside ${directory.path} (relative, no "..")',
        relativePath,
      );
    }
    return File(
      '${directory.path}${Platform.pathSeparator}'
      '${safe.replaceAll('/', Platform.pathSeparator)}',
    );
  }

  /// Whether [relativePath] is a file of the mocks format: the core's
  /// rule, [DevMockSet.isMockFile] (dev_mocks.yaml, or a file under
  /// endpoints/, scenarios/ or bodies/ other than Markdown). Other files
  /// (READMEs, notes, scripts) are never served or exported.
  static bool isMockFile(String relativePath) =>
      DevMockSet.isMockFile(relativePath);

  /// Every mock file of the folder ([isMockFile]) by path relative to it,
  /// with `/`; dot folders and files (`.generated/`, `.gitignore`) are
  /// skipped, and so are files that are not UTF-8 text.
  Map<String, String> readFiles() => _read().files;

  /// The files [readFiles] skips because they are not UTF-8 text or cannot
  /// be read.
  List<String> unreadableFiles() => _read().unreadable;

  ({Map<String, String> files, List<String> unreadable}) _read() {
    final files = <String, String>{};
    final unreadable = <String>[];
    if (!directory.existsSync()) return (files: files, unreadable: unreadable);
    final entities = directory.listSync(recursive: true, followLinks: false)
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entities) {
      if (entity is! File) continue;
      final relative = relativePathOf(entity);
      if (relative.split('/').any((part) => part.startsWith('.'))) continue;
      if (!isMockFile(relative)) continue;
      try {
        files[relative] = entity.readAsStringSync();
      } on FileSystemException {
        unreadable.add(relative);
      }
    }
    return (files: files, unreadable: unreadable);
  }

  /// [entity]'s path relative to the folder, with `/`.
  String relativePathOf(FileSystemEntity entity) =>
      devMockRelativePath(directory.path, entity.path);

  /// The set in the folder, checked with [privacyCheck].
  DevMockSet load({DevMockPrivacyCheck? privacyCheck}) {
    final (:files, :unreadable) = _read();
    final set = DevMockSet.load(files, privacyCheck: privacyCheck);
    if (unreadable.isEmpty) return set;
    return DevMockSet(
      manifest: set.manifest,
      endpoints: set.endpoints,
      scenarios: set.scenarios,
      files: set.files,
      root: set.root,
      issues: [
        for (final file in unreadable)
          DevMockIssue.error(
            file,
            '',
            'is not UTF-8 text, so it is left out. Save it as UTF-8 (or '
                'delete it).',
          ),
        ...set.issues,
      ],
    );
  }

  /// Writes [content] (a String or bytes) at [relativePath], creating
  /// folders.
  void write(String relativePath, Object content) {
    final file = fileAt(relativePath);
    file.parent.createSync(recursive: true);
    switch (content) {
      case final String text:
        file.writeAsStringSync(text);
      case final List<int> bytes:
        file.writeAsBytesSync(bytes);
      default:
        throw ArgumentError.value(content, 'content', 'String or bytes');
    }
  }
}

/// [path] relative to [base], with `/` separators.
String devMockRelativePath(String base, String path) {
  String normal(String value) => value.replaceAll(r'\', '/');
  final from = normal(base).endsWith('/') ? normal(base) : '${normal(base)}/';
  final to = normal(path);
  return to.startsWith(from) ? to.substring(from.length) : to;
}
