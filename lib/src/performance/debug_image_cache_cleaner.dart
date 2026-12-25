import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:flutter/painting.dart';

/// Empties the in-memory image cache, then the app's own image caches
/// (`DevScopeConfig.clearImageCaches`, for example images saved on disk),
/// so every image loads again.
Future<void> clearDebugImageCaches() async {
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  final clearAppImageCaches = DebugKitRuntime.config.clearImageCaches;
  if (clearAppImageCaches == null) return;
  try {
    await clearAppImageCaches();
  } catch (error, stackTrace) {
    DebugKitRuntime.talker.warning(
      'Could not empty the app image caches',
      error,
      stackTrace,
    );
  }
}
