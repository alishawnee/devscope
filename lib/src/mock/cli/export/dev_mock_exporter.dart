import 'package:devscope/src/mock/core/dev_mock_set.dart';

/// What an exporter gets: the valid set, the raw files of the mocks
/// folder, and where they live.
final class DevMockExportInput {
  /// The input of one export.
  const DevMockExportInput({
    required this.set,
    required this.files,
    required this.dir,
    required this.now,
  });

  /// The mocks, read and checked.
  final DevMockSet set;

  /// Every file of the mocks folder by relative path, as on disk.
  final Map<String, String> files;

  /// The mocks folder as given on the command line (`mocks`).
  final String dir;

  /// The time of the export.
  final DateTime now;
}

/// What an exporter made.
final class DevMockExportResult {
  /// [files] (relative to the output, String or bytes) and [notes].
  const DevMockExportResult({required this.files, this.notes = const []});

  /// The files to write, by path relative to the output.
  final Map<String, Object> files;

  /// What the target cannot express, one line each.
  final List<String> notes;
}

/// Turns mocks into another tool's format: `mock export <name>`.
///
/// Add one by implementing this and registering it in
/// `devMockExporters`.
abstract interface class DevMockExporter {
  /// The name on the command line (`wiremock`).
  String get name;

  /// One line for `mock export --help`.
  String get description;

  /// Where the output goes by default, given the mocks folder [dir].
  String defaultOut(String dir);

  /// Whether the output is a single file (else a folder).
  bool get writesFile;

  /// The exported files for [input].
  DevMockExportResult export(DevMockExportInput input);
}
