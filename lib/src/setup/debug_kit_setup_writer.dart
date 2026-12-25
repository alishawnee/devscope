import 'dart:io';

import 'package:path/path.dart' as p;

/// The file at [relativePath] (written with `/`) under [root], joined as
/// a file path: never read as a URI, so `#`, `?` or `%` stay plain
/// characters.
File debugKitSetupFile(Directory root, String relativePath) =>
    File(p.joinAll([root.path, ...p.posix.split(relativePath)]));

/// What [writeDebugKitSetupFiles] did: the paths it wrote, the paths it
/// left alone because they were already there, and the error that stopped
/// it (a read-only folder, a missing permission), if one did.
typedef DebugKitSetupWriteResult = ({
  List<String> written,
  List<String> kept,
  FileSystemException? failure,
});

/// Whether [folder] (relative to [root], inside `lib/` by its name) is still
/// inside `lib/` once symbolic links are followed: a link under `lib/` that
/// points elsewhere would take the files out of the app.
///
/// The deepest part of [folder] that exists is resolved; the rest is created
/// by the command, so it holds no link.
bool isDebugKitSetupFolderInsideLib(Directory root, String folder) {
  final lib = Directory(p.join(root.path, 'lib'));
  // Without lib/ there is no link to follow (the writer creates it).
  if (!lib.existsSync()) return true;
  final libPath = lib.resolveSymbolicLinksSync();
  var existing = Directory(debugKitSetupFile(root, folder).path);
  while (!existing.existsSync()) {
    existing = existing.parent;
  }
  final resolvedPath = existing.resolveSymbolicLinksSync();
  return resolvedPath == libPath ||
      resolvedPath.startsWith('$libPath${Platform.pathSeparator}');
}

/// Writes [files] (relative path to content) under [root].
///
/// A file that is already there is kept unless [isForced]: the command
/// never overwrites what it wrote before, which the app may have edited.
/// Paths in the result are the relative paths of [files]. A file that
/// cannot be written stops the writing; the files written before it are
/// still listed.
DebugKitSetupWriteResult writeDebugKitSetupFiles(
  Map<String, String> files, {
  required Directory root,
  required bool isForced,
}) {
  final written = <String>[];
  final kept = <String>[];
  for (final MapEntry(key: path, value: content) in files.entries) {
    final file = debugKitSetupFile(root, path);
    if (file.existsSync() && !isForced) {
      kept.add(path);
      continue;
    }
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    } on FileSystemException catch (error) {
      return (written: written, kept: kept, failure: error);
    }
    written.add(path);
  }
  return (written: written, kept: kept, failure: null);
}
