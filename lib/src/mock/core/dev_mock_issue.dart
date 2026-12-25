/// How serious a [DevMockIssue] is.
enum DevMockIssueSeverity {
  /// The file, or the part of it named by the issue, is not used: an
  /// endpoint with an error is left out of the set. `mock validate` exits 1.
  error,

  /// Used, but probably not what was meant (an unknown key, an ignored
  /// value). `mock validate` still exits 0.
  warning,

  /// A note, such as a file that is not part of the mocks.
  info,
}

/// One problem found while reading or checking mocks: what is wrong, where,
/// and how to fix it.
///
/// [toString] reads like a compiler message:
/// `endpoints/auth/otp.yaml:12: responses[1].status: must be …`.
final class DevMockIssue {
  /// An issue in [file] at [keyPath].
  const DevMockIssue({
    required this.severity,
    required this.file,
    required this.message,
    this.keyPath = '',
    this.line,
  });

  /// An [DevMockIssueSeverity.error].
  const DevMockIssue.error(this.file, this.keyPath, this.message, {this.line})
    : severity = DevMockIssueSeverity.error;

  /// A [DevMockIssueSeverity.warning].
  const DevMockIssue.warning(this.file, this.keyPath, this.message, {this.line})
    : severity = DevMockIssueSeverity.warning;

  /// A [DevMockIssueSeverity.info].
  const DevMockIssue.info(this.file, this.keyPath, this.message, {this.line})
    : severity = DevMockIssueSeverity.info;

  /// How serious the issue is.
  final DevMockIssueSeverity severity;

  /// The file, relative to the mocks root (`endpoints/auth/otp.yaml`); empty
  /// for an issue about the whole set.
  final String file;

  /// Where in the file, as keys and list indexes
  /// (`responses[1].when.body.phone`); empty for the whole file.
  final String keyPath;

  /// What is wrong and how to fix it, as one or two sentences.
  final String message;

  /// The 1-based line in [file], when known.
  final int? line;

  /// Whether this is an [DevMockIssueSeverity.error].
  bool get isError => severity == DevMockIssueSeverity.error;

  /// The issue as JSON, for `mock validate --json`.
  Map<String, Object?> toJson() => {
    'severity': severity.name,
    'file': file,
    if (line != null) 'line': line,
    if (keyPath.isNotEmpty) 'keyPath': keyPath,
    'message': message,
  };

  @override
  String toString() {
    final location = StringBuffer(file.isEmpty ? '(mocks)' : file);
    if (line != null) location.write(':$line');
    final key = keyPath.isEmpty ? '' : ' $keyPath:';
    return '${severity.name}: $location:$key $message';
  }
}

/// Thrown when mocks that must be valid are not, such as
/// `DevMockSet.throwIfInvalid`; [issues] are the errors found.
final class DevMockException implements Exception {
  /// An exception for [issues].
  const DevMockException(this.issues);

  /// The issues found; at least one is an error.
  final List<DevMockIssue> issues;

  @override
  String toString() =>
      'DevMockException: ${issues.length} issue(s)\n${issues.join('\n')}';
}
