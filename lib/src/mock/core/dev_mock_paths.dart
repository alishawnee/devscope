/// [path] with `/` separators when it is relative and stays inside its
/// folder; null when it is empty, absolute (`/x`, `\x`, `~/x`, `C:x`) or
/// has a `..` segment.
///
/// `\` is read as `/`, and empty and `.` segments are dropped
/// (`./bodies\a.json` is `bodies/a.json`). The one rule for a path inside
/// a mocks folder: the parser stores a `bodyFile` with it, and the
/// command line reads and writes files with it.
String? devMockSafeRelativePath(String path) {
  final normal = path.replaceAll(r'\', '/');
  if (normal.isEmpty ||
      normal.startsWith('/') ||
      normal.startsWith('~') ||
      normal.contains(':')) {
    return null;
  }
  final parts = normal
      .split('/')
      .where((part) => part.isNotEmpty && part != '.');
  if (parts.isEmpty || parts.any((part) => part == '..')) return null;
  return parts.join('/');
}
