import 'dart:async';

import 'package:devscope/src/performance/debug_image_cache_cleaner.dart';
import 'package:devscope/src/performance/debug_performance_metrics.dart';
import 'package:devscope/src/performance/debug_performance_rows.dart';
import 'package:devscope/src/performance/images/debug_images_screen.dart';
import 'package:devscope/src/performance/leaks/debug_closed_pages.dart';
import 'package:devscope/src/performance/leaks/debug_closed_pages_screen.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device.dart';
import 'package:devscope/src/performance/weak_device/debug_weak_device_screen.dart';
import 'package:devscope/src/platform/debug_platform.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Startup time, frame times and the slow-frame log, memory and the image
/// cache, refreshed every second, with the performance overlay switch.
/// Frame times in a debug build are far slower than in release: compare
/// them with each other, and profile a release build for real figures.
class DebugPerformanceScreen extends StatefulWidget {
  const DebugPerformanceScreen({super.key, this.uiOverrides, this.metrics});

  /// [DebugUiOverrides.instance] when null.
  final DebugUiOverrides? uiOverrides;

  /// [DebugPerformanceMetrics.instance] when null.
  final DebugPerformanceMetrics? metrics;

  /// The slow frames listed, newest first.
  static const int shownSlowFrames = 30;

  @override
  State<DebugPerformanceScreen> createState() => _DebugPerformanceScreenState();
}

class _DebugPerformanceScreenState extends State<DebugPerformanceScreen>
    with DebugDarkModeWhileOpen {
  Timer? refreshTimer;

  DebugUiOverrides get uiOverrides =>
      widget.uiOverrides ?? DebugUiOverrides.instance;

  @override
  void initState() {
    super.initState();
    // Frame figures change every frame: read once a second, not on each
    // metrics notification, which would rebuild the screen every frame.
    refreshTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
    uiOverrides.addListener(refresh);
  }

  @override
  void didUpdateWidget(DebugPerformanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldOverrides = oldWidget.uiOverrides ?? DebugUiOverrides.instance;
    if (identical(oldOverrides, uiOverrides)) return;
    oldOverrides.removeListener(refresh);
    uiOverrides.addListener(refresh);
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    uiOverrides.removeListener(refresh);
    super.dispose();
  }

  void refresh() => setState(() {});

  void openWeakDevice() => unawaited(
    Navigator.of(context).push(
      debugKitRoute<void>(builder: (context) => const DebugWeakDeviceScreen()),
    ),
  );

  void openClosedPages() => unawaited(
    Navigator.of(context).push(
      debugKitRoute<void>(builder: (context) => const DebugClosedPagesScreen()),
    ),
  );

  void openImages() => unawaited(
    Navigator.of(context).push(
      debugKitRoute<void>(builder: (context) => const DebugImagesScreen()),
    ),
  );

  Future<void> clearImageCache() async {
    await clearDebugImageCaches();
    if (!mounted) return;
    DkToast.showSuccess(context, 'Image cache cleared');
  }

  @override
  Widget build(BuildContext context) {
    final metrics = widget.metrics ?? DebugPerformanceMetrics.instance;
    final overrides = uiOverrides;
    final imageCache = PaintingBinding.instance.imageCache;
    final slowFrames = metrics.slowFrames
        .take(DebugPerformanceScreen.shownSlowFrames)
        .toList();

    final slowScreens = debugSlowScreenRows(metrics);
    return DkPanelPage(
      title: const DkText('Performance', style: DkTextStyle.titleLg),
      actions: [
        DkIconButton.sm(
          icon: Icons.speed,
          tooltip: overrides.isPerformanceOverlayShown
              ? 'Hide the performance overlay'
              : 'Show the performance overlay',
          iconColor: DkColors.white,
          onPressed: () => overrides.setPerformanceOverlayShown(
            !overrides.isPerformanceOverlayShown,
          ),
        ),
      ],
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          const DkText(
            'Debug builds run far slower than release: compare these '
            'figures with each other, and profile a release build for '
            'real ones.',
            style: DkTextStyle.caption,
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Frames',
            icon: Icons.timer_outlined,
            iconColor: DkColors.info,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DebugKeyValueBlock(entries: debugFrameRows(metrics)),
                DkSpacing.verticalSpaceMd,
                DkButton.secondary(
                  text: DebugWeakDevice.instance.slowdown > 1
                      ? 'Weak device (${DebugWeakDevice.instance.slowdown}x '
                            'slower now)'
                      : 'Weak device',
                  icon: Icons.slow_motion_video,
                  isFullWidth: true,
                  onPressed: openWeakDevice,
                ),
              ],
            ),
          ),
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Memory',
            icon: Icons.memory,
            iconColor: DkColors.info,
            trailing: DkIconButton.sm(
              icon: Icons.cleaning_services_outlined,
              tooltip: 'Clear image cache',
              iconColor: DkColors.white,
              onPressed: clearImageCache,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DebugKeyValueBlock(
                  entries: debugMemoryRows(
                    currentResidentBytes: DebugPlatform.currentMemoryBytes,
                    peakResidentBytes: DebugPlatform.peakMemoryBytes,
                    imageCacheCount: imageCache.currentSize,
                    imageCacheBytes: imageCache.currentSizeBytes,
                    imageCacheMaximumBytes: imageCache.maximumSizeBytes,
                    liveImageCount: imageCache.liveImageCount,
                  ),
                ),
                DkSpacing.verticalSpaceMd,
                DkButton.secondary(
                  text: 'Images on the open pages',
                  icon: Icons.photo_library_outlined,
                  isFullWidth: true,
                  onPressed: openImages,
                ),
                if (DebugClosedPages.isSupported) ...[
                  DkSpacing.verticalSpaceSm,
                  DkButton.secondary(
                    text: 'Closed pages still in memory',
                    icon: Icons.water_drop_outlined,
                    isFullWidth: true,
                    onPressed: openClosedPages,
                  ),
                ],
              ],
            ),
          ),
          if (slowScreens.isNotEmpty) ...[
            DkSpacing.verticalSpaceMd,
            DebugSectionCard(
              title: 'Slow screens',
              icon: Icons.layers_outlined,
              iconColor: DkColors.warning,
              child: DebugKeyValueBlock(entries: slowScreens),
            ),
          ],
          DkSpacing.verticalSpaceMd,
          DebugSectionCard(
            title: 'Slow frames (newest first)',
            icon: Icons.warning_amber_outlined,
            iconColor: DkColors.warning,
            trailing: DkIconButton.sm(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Clear slow frames',
              iconColor: DkColors.white,
              onPressed: slowFrames.isEmpty
                  ? null
                  : () => setState(metrics.clearSlowFrames),
            ),
            child: slowFrames.isEmpty
                ? const DkText('None yet.', style: DkTextStyle.caption)
                : DebugKeyValueBlock(entries: debugSlowFrameRows(slowFrames)),
          ),
        ],
      ),
    );
  }
}
