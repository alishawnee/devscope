import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// The platform values the kit shows (Android, iOS, desktop).
abstract final class DebugPlatform {
  static String get operatingSystem => Platform.operatingSystem;
  static String get operatingSystemVersion => Platform.operatingSystemVersion;
  static int? get processorCount => Platform.numberOfProcessors;
  static String get localeName => Platform.localeName;
  static String get dartVersion => Platform.version;

  /// Whether this runs under `flutter test`.
  static bool get isRunningTests =>
      Platform.environment.containsKey('FLUTTER_TEST');

  /// The app's resident memory now and at its peak, in bytes.
  static int? get currentMemoryBytes => ProcessInfo.currentRss;
  static int? get peakMemoryBytes => ProcessInfo.maxRss;

  /// Ends the app at once; null where an app cannot (the web).
  static void Function()? get closeApp =>
      () => exit(0);
}

/// One text file the kit keeps (its crashes), in the app's private support
/// folder unless a folder is given.
class DebugTextFile {
  DebugTextFile(this.fileName, {Future<String> Function()? directoryPath})
    : _directoryPath =
          directoryPath ??
          (() async => (await getApplicationSupportDirectory()).path);

  final String fileName;
  final Future<String> Function() _directoryPath;

  /// Done when the last write or delete asked for is, failed or not.
  Future<void> _lastChange = Future.value();

  Future<void> _inOrder(Future<void> Function() change) {
    final result = _lastChange.then((_) => change());
    _lastChange = result.catchError((Object _) {});
    return result;
  }

  /// The text, or null when there is no file.
  Future<String?> read() async {
    final file = await _file();
    return file.existsSync() ? file.readAsString() : null;
  }

  /// Writes [text] to a temporary file next to it, then renames that over
  /// the file: a kill mid-write leaves the old file whole, never half of
  /// the new one.
  ///
  /// Writes and deletes run one at a time, in the order they were asked for:
  /// the file ends with the last one.
  Future<void> write(String text) => _inOrder(() => _write(text));

  Future<void> _write(String text) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temporaryFile = File('${file.path}$temporarySuffix');
    await temporaryFile.writeAsString(text, flush: true);
    await temporaryFile.rename(file.path);
  }

  /// Deletes the file, and a temporary one a killed write left behind.
  Future<void> delete() => _inOrder(_delete);

  Future<void> _delete() async {
    final file = await _file();
    if (file.existsSync()) await file.delete();
    final temporaryFile = File('${file.path}$temporarySuffix');
    if (temporaryFile.existsSync()) await temporaryFile.delete();
  }

  /// What [write] adds to the file name for the file it writes first.
  static const String temporarySuffix = '.tmp';

  Future<File> _file() async =>
      File('${await _directoryPath()}${Platform.pathSeparator}$fileName');
}
