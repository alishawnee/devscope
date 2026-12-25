import 'package:devscope/src/performance/debug_frame_sample.dart';
import 'package:devscope/src/performance/debug_performance_metrics.dart';
import 'package:devscope/src/shared/debug_file_size.dart';

/// The frame rows of the debug Performance screen.
Map<String, String> debugFrameRows(DebugPerformanceMetrics metrics) {
  final averages = metrics.recentAverages;
  final timeToFirstFrame = metrics.timeToFirstFrame;
  return {
    'Startup (main to first frame)': timeToFirstFrame == null
        ? 'not measured'
        : '${timeToFirstFrame.inMilliseconds} ms',
    'Frames seen': '${metrics.frameCount}',
    'Slow frames (over 16.7 ms)': '${metrics.slowFrameCount}',
    if (averages != null) ...{
      'Average build (last ${DebugPerformanceMetrics.recentFrameCapacity})':
          debugMillisecondsLabel(averages.build),
      'Average raster (last ${DebugPerformanceMetrics.recentFrameCapacity})':
          debugMillisecondsLabel(averages.raster),
    },
  };
}

/// The memory rows: the process's resident memory now and at its peak, and
/// the image cache.
Map<String, String> debugMemoryRows({
  required int? currentResidentBytes,
  required int? peakResidentBytes,
  required int imageCacheCount,
  required int imageCacheBytes,
  required int imageCacheMaximumBytes,
  required int liveImageCount,
}) {
  return {
    'Memory now (RSS)': currentResidentBytes == null
        ? 'unknown'
        : debugFileSizeLabel(currentResidentBytes),
    'Memory peak (RSS)': peakResidentBytes == null
        ? 'unknown'
        : debugFileSizeLabel(peakResidentBytes),
    'Image cache':
        '$imageCacheCount images, ${debugFileSizeLabel(imageCacheBytes)} '
        'of ${debugFileSizeLabel(imageCacheMaximumBytes)}',
    'Live images': '$liveImageCount',
  };
}

/// One slow frame as a row: when, its build and raster times, its screen.
MapEntry<String, String> debugSlowFrameRow(DebugFrameSample frame) {
  final time = frame.finishedAt.toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return MapEntry(
    '${twoDigits(time.hour)}:${twoDigits(time.minute)}:'
        '${twoDigits(time.second)}.${time.millisecond.toString().padLeft(3, '0')}',
    'build ${debugMillisecondsLabel(frame.buildDuration)}, '
        'raster ${debugMillisecondsLabel(frame.rasterDuration)}'
        '${frame.screen == null ? '' : '\n${frame.screen}'}'
        '${frame.slowdown > 1 ? '\nWeak device: ${frame.slowdown}x slower' : ''}',
  );
}

/// The screens with slow frames, as rows: how many, and the longest.
Map<String, String> debugSlowScreenRows(DebugPerformanceMetrics metrics) => {
  for (final (:screen, :slowdown, :count, :worst) in metrics.slowScreens)
    slowdown > 1 ? '$screen (weak device, ${slowdown}x slower)' : screen:
        '$count slow, longest ${debugMillisecondsLabel(worst)}',
};

/// [frames] as rows, in their order. Flutter hands frames over in batches,
/// so several can have the same time: the later ones get a number.
Map<String, String> debugSlowFrameRows(Iterable<DebugFrameSample> frames) {
  final rows = <String, String>{};
  for (final frame in frames) {
    final row = debugSlowFrameRow(frame);
    var key = row.key;
    for (var number = 2; rows.containsKey(key); number++) {
      key = '${row.key} ($number)';
    }
    rows[key] = row.value;
  }
  return rows;
}

/// `12.3 ms`.
String debugMillisecondsLabel(Duration duration) =>
    '${(duration.inMicroseconds / 1000).toStringAsFixed(1)} ms';
