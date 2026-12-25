import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/performance/debug_image_cache_cleaner.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/storage/debug_storage.dart';

/// Erases what the app keeps on the device, for the Start fresh tool: every
/// entry of the [storages] that can delete, then the app's own cleanup
/// ([clearAppData]), then the image caches.
class DebugFreshStart {
  DebugFreshStart({
    required List<DebugStorage> storages,
    required this.clearAppData,
  }) : erasedStorages = [
         for (final storage in storages)
           if (storage.remove != null) storage,
       ],
       keptStorages = [
         for (final storage in storages)
           if (storage.remove == null) storage,
       ];

  /// From the app's configuration.
  factory DebugFreshStart.ofApp() => DebugFreshStart(
    storages: DebugKitRuntime.config.storages,
    clearAppData: DebugKitRuntime.config.clearAppData,
  );

  final List<DebugStorage> erasedStorages;

  /// Read-only storages: the kit has no way to empty them.
  final List<DebugStorage> keptStorages;

  final FutureOr<void> Function()? clearAppData;

  /// Whether there is anything to erase.
  bool get isPossible => erasedStorages.isNotEmpty || clearAppData != null;

  /// How the app's own cleanup is named in the tool.
  static const String appCleanupLabel = "The app's own cleanup";

  /// The longest wait for one answer of a storage.
  static const Duration storageTimeout = Duration(seconds: 10);

  /// The longest wait for [clearAppData].
  static const Duration cleanupTimeout = Duration(seconds: 30);

  /// Reads of one storage before giving up: it gives a part of its entries
  /// each time (a table read with a limit), or fills up again meanwhile.
  static const int _maxReads = 1000;

  /// Erases everything it can and returns the names of what failed, which
  /// the logs explain. One failure does not stop the rest.
  Future<List<String>> run() async {
    final failed = <String>[];
    Future<void> attempt(String name, Future<void> Function() erase) async {
      try {
        await erase();
      } catch (error, stackTrace) {
        failed.add(name);
        DebugKitRuntime.talker.warning(
          'Start fresh: $name could not be erased',
          SensitiveDataRedactor.standard.redactText('$error'),
          stackTrace,
        );
      }
    }

    for (final storage in erasedStorages) {
      await attempt(storage.name, () => _empty(storage));
    }
    final clearAppData = this.clearAppData;
    if (clearAppData != null) {
      await attempt(
        appCleanupLabel,
        () => Future.sync(clearAppData).timeout(cleanupTimeout),
      );
    }
    // Logs its own failure; an image left behind is no reason to stop.
    await clearDebugImageCaches().timeout(storageTimeout, onTimeout: () {});
    return failed;
  }

  static Future<void> _empty(DebugStorage storage) async {
    final deletedKeys = <String>{};
    for (var reads = 0; reads < _maxReads; reads++) {
      final entries = await Future.sync(storage.read).timeout(storageTimeout);
      if (entries.isEmpty) return;
      // A copy: the app may hand its own live map.
      for (final key in entries.keys.toList()) {
        if (!deletedKeys.add(key)) {
          throw StateError('a deleted entry is still there');
        }
        await Future.sync(() => storage.remove!(key)).timeout(storageTimeout);
      }
    }
    throw StateError('it still has entries');
  }
}
