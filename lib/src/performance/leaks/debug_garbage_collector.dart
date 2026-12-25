import 'dart:async';
import 'dart:developer';

/// Makes Dart free the memory nothing uses any more: true once it did, false
/// when it had not after [timeout].
///
/// Dart has no call for it, so memory is filled and dropped until it collects
/// by itself [cycles] times: an object can take more than one. Works in
/// release builds; on the web nothing tells when it happens.
Future<bool> collectDebugGarbage({
  int cycles = 3,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final target = reachabilityBarrier + cycles;
  final stopwatch = Stopwatch()..start();
  final filling = <List<int>>[];
  while (reachabilityBarrier < target) {
    if (stopwatch.elapsed > timeout) return false;
    // Lets the app draw meanwhile.
    await Future<void>.delayed(Duration.zero);
    filling.add(List<int>.generate(30000, (index) => index));
    if (filling.length > 100) filling.removeAt(0);
  }
  return true;
}
