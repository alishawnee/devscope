//
// What the kit reads from the platform, without `dart:io` on the web:
// Android, iOS and desktop get the real values, the web "unknown" ones and
// in-memory crash storage.
export 'debug_platform_web.dart' if (dart.library.io) 'debug_platform_io.dart';
