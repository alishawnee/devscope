/// [bytes] as a short size for people: `512 B`, `82 KB`, `1.2 MB`.
String debugFileSizeLabel(int bytes) {
  const bytesPerKilobyte = 1024;
  const bytesPerMegabyte = bytesPerKilobyte * 1024;
  if (bytes < bytesPerKilobyte) return '$bytes B';
  final kilobytes = (bytes / bytesPerKilobyte).round();
  // 1023.5 KB and up rounds to 1024 KB: shown as 1.0 MB instead.
  if (kilobytes < bytesPerKilobyte) return '$kilobytes KB';
  return '${(bytes / bytesPerMegabyte).toStringAsFixed(1)} MB';
}
