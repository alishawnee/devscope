/// The platform values the kit shows, on the web (no `dart:io`).
abstract final class DebugPlatform {
  static String get operatingSystem => 'web';
  static String get operatingSystemVersion => 'unknown';
  static int? get processorCount => null;
  static String get localeName => 'unknown';
  static String get dartVersion => 'unknown';
  static bool get isRunningTests => false;
  static int? get currentMemoryBytes => null;
  static int? get peakMemoryBytes => null;
  static void Function()? get closeApp => null;
}

/// On the web, the kit's file is kept in memory for the session.
class DebugTextFile {
  DebugTextFile(this.fileName, {Future<String> Function()? directoryPath});

  final String fileName;
  String? _text;

  Future<String?> read() async => _text;

  Future<void> write(String text) async => _text = text;

  Future<void> delete() async => _text = null;

  /// What the file written first is named after, on other platforms.
  static const String temporarySuffix = '.tmp';
}
