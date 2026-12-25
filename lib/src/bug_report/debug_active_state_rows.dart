import 'package:devscope/src/clock/debug_clock.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos_settings.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/ui_overrides/debug_color_vision.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:flutter/painting.dart';

/// What the debug panel was faking when a bug report was made: the app's
/// own (`DevScopeConfig.activeStateRows`, such as mock data), a switched
/// environment, network chaos, a moved clock, another app version, a weak
/// device and look overrides. Empty when nothing was, so a reader knows whether
/// the bug is real.
Map<String, String> debugActiveStateRows({
  Map<String, String> appRows = const {},
  Map<String, String> featureFlagOverrides = const {},
  required String? switchedEnvironment,
  required DebugNetworkChaosSettings chaosSettings,
  required DebugUiOverrides uiOverrides,
  Duration clockOffset = Duration.zero,
  String? pretendedVersion,
  int slowdown = 1,
  bool hasLittleImageMemory = false,
}) {
  final chaosParts = [
    if (chaosSettings.latency > Duration.zero)
      'delay ${chaosSettings.latency.inMilliseconds} ms',
    if (chaosSettings.globalFault != DebugNetworkFault.none)
      'every request ${chaosSettings.globalFault.label}',
    if (chaosSettings.dropRate > 0)
      '${(chaosSettings.dropRate * 100).round()}% of requests lost',
    for (final rule in chaosSettings.rules)
      '${rule.pathContains}: ${rule.summary}',
    if (chaosSettings.isSessionExpiryArmed) 'session expiry armed',
  ];
  final textScale = uiOverrides.textScale;
  final forcedDirection = uiOverrides.forcedDirection;
  final lookParts = [
    if (textScale != null) 'text scale ${textScale}x',
    if (uiOverrides.screenSize case final screenSize?)
      'screen ${screenSize.dimensions}',
    if (forcedDirection != null)
      forcedDirection == TextDirection.rtl ? 'right to left' : 'left to right',
    if (uiOverrides.colorVision != DebugColorVision.normal)
      uiOverrides.colorVision.label,
    if (uiOverrides.isGridShown) 'spacing grid',
    if (uiOverrides.areLayoutBoundsShown) 'layout bounds',
    if (uiOverrides.areAnimationsSlow) 'slow animations',
    if (uiOverrides.isPerformanceOverlayShown) 'performance overlay',
    if (uiOverrides.isInspectorOn) 'widget inspector',
    if (uiOverrides.areTouchesShown) 'taps shown',
    if (uiOverrides.isTapTargetAuditShown) 'tap target audit',
    if (uiOverrides.isCutTextShown) 'cut-off texts',
    if (uiOverrides.isScreenReaderViewShown) 'screen reader view',
    if (uiOverrides.areOversizedImagesShown) 'oversized images',
    if (uiOverrides.areRepaintsShown) 'repaint rainbow',
  ];
  final weakDeviceParts = [
    if (slowdown > 1) '${slowdown}x slower',
    if (hasLittleImageMemory) 'little memory for images',
  ];
  return {
    ...appRows,
    if (switchedEnvironment != null)
      'Environment': 'switched to $switchedEnvironment',
    if (chaosParts.isNotEmpty) 'Network chaos': chaosParts.join(', '),
    if (clockOffset != Duration.zero)
      'App clock': debugClockOffsetLabel(clockOffset),
    if (pretendedVersion != null)
      'App version': 'shown to the app as $pretendedVersion',
    if (weakDeviceParts.isNotEmpty) 'Weak device': weakDeviceParts.join(', '),
    if (lookParts.isNotEmpty) 'Look overrides': lookParts.join(', '),
    if (featureFlagOverrides.isNotEmpty)
      'Feature flag overrides': [
        for (final flag in featureFlagOverrides.entries)
          '${flag.key}=${flag.value}',
      ].join(', '),
  };
}
