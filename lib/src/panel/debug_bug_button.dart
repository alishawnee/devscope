import 'dart:async';
import 'dart:math' as math;

import 'package:devscope/src/bug_report/debug_bug_report_screen.dart';
import 'package:devscope/src/bug_report/recording/debug_screen_recorder.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/crashes/debug_crash_store.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, DragStartBehavior;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The draggable bug button. A tap opens the panel through
/// [DebugPanelOpener] (which keeps the screen and route for the bug report);
/// a long press runs `DevScopeConfig.onBugButtonLongPress`. Hidden while
/// the panel is open.
///
/// While the steps of a bug are recorded it is the red stop button: a tap
/// ends the recording and opens the bug report with it. Once the recording
/// is full it turns green, and says so.
///
/// It starts at the trailing edge of the reading direction (the right in
/// English, the left in Arabic), where rows end in icons rather than text,
/// and then stays where it is (dragged or not) when the language changes.
class DebugBugButton extends StatefulWidget implements DebugPanelOverlayWidget {
  const DebugBugButton({super.key});

  /// The "QA" badge on the button in a QA build (`DebugKit.isQaBuild`).
  static const Key qaBadgeKey = ValueKey('debug-qa-build-badge');

  @override
  State<DebugBugButton> createState() => _DebugBugButtonState();
}

class _DebugBugButtonState extends State<DebugBugButton> {
  static const double _buttonSize = 52;

  /// The gap between the button and the screen edge it starts at.
  static const double _edgeGap = 12;

  /// How far a finger moves before the button is dragged rather than
  /// tapped: a pan starts at twice this.
  static const double _dragTouchSlop = 4;

  Offset? _offset;

  @override
  void initState() {
    super.initState();
    DebugPanelState.isOpen.addListener(_rebuildOutsideBuild);
    DebugPanelOpener.isCapturing.addListener(_rebuildOutsideBuild);
    DebugPanelOpener.isUnlocking.addListener(_rebuildOutsideBuild);
    DebugCrashStore.instance.addListener(_rebuildOutsideBuild);
    DebugScreenRecorder.instance.addListener(_rebuildOutsideBuild);
  }

  @override
  void dispose() {
    DebugPanelState.isOpen.removeListener(_rebuildOutsideBuild);
    DebugPanelOpener.isCapturing.removeListener(_rebuildOutsideBuild);
    DebugPanelOpener.isUnlocking.removeListener(_rebuildOutsideBuild);
    DebugCrashStore.instance.removeListener(_rebuildOutsideBuild);
    DebugScreenRecorder.instance.removeListener(_rebuildOutsideBuild);
    super.dispose();
  }

  /// The panel opens and closes, and crashes arrive, while routes are
  /// built (a quick action that navigates closes it mid-build).
  void _rebuildOutsideBuild() => debugRunOutsideBuild(() {
    if (mounted) setState(() {});
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Placed once, at the trailing edge of the reading direction then, and
    // kept whatever the language changes to.
    // Not before the screen has a size: an Android release build can start
    // with none, and the button would stay in the corner.
    final size = MediaQuery.sizeOf(context);
    if (size.isEmpty) return;
    _offset ??= _startOffset(size, Directionality.of(context));
  }

  static Offset _startOffset(Size size, TextDirection direction) {
    final maxLeft = math.max(0.0, size.width - _buttonSize);
    final maxTop = math.max(0.0, size.height - _buttonSize);
    return Offset(
      direction == TextDirection.rtl ? _edgeGap : maxLeft - _edgeGap,
      maxTop / 2,
    );
  }

  /// [offset] kept on a screen of [size]: a smaller screen (a rotation, a
  /// split view) pulls the button back inside.
  static Offset _onScreen(Offset offset, Size size) => Offset(
    offset.dx.clamp(0.0, math.max(0.0, size.width - _buttonSize)),
    offset.dy.clamp(0.0, math.max(0.0, size.height - _buttonSize)),
  );

  /// Moves the button by [delta], kept on screen.
  ///
  /// Adds to the current spot, not to the one the last build drew: a phone
  /// sends several touch moves per frame (120 Hz and more), and adding each
  /// to the drawn spot kept only the last, so the button trailed the finger.
  void _moveBy(Offset delta) {
    final size = MediaQuery.sizeOf(context);
    setState(() => _offset = _onScreen(_offset! + delta, size));
  }

  void _openPanel() {
    final navigator = Navigator.maybeOf(context);
    if (navigator != null) unawaited(DebugPanelOpener.open(navigator));
  }

  Future<void> _stopRecording() async {
    final navigator = Navigator.maybeOf(context);
    await DebugScreenRecorder.instance.stop();
    if (navigator != null && navigator.mounted) {
      await openDebugBugReport(navigator);
    }
  }

  @override
  Widget build(BuildContext context) {
    final placedAt = _offset;
    // Hidden until it has a place, while the panel is open, while the
    // screen is captured, while the access gate asks, and while the kit is
    // inert (a QA build that expired).
    if (placedAt == null ||
        DebugPanelState.isOpen.value ||
        DebugPanelOpener.isCapturing.value ||
        DebugPanelOpener.isUnlocking.value ||
        !DebugKitRuntime.isEnabled) {
      return const SizedBox.shrink();
    }
    final isQaBuild = DebugQaBuild.isQaBuild;
    final recorder = DebugScreenRecorder.instance;
    final isRecording = recorder.isRecording;
    final isFull = isRecording && recorder.isFull;

    final size = MediaQuery.sizeOf(context);
    final onLongPress = DebugKitRuntime.config.onBugButtonLongPress;

    final offset = _onScreen(placedAt, size);

    return Positioned(
      left: offset.dx,
      top: offset.dy,
      // A drag starts after a few pixels instead of Flutter's default (twice
      // the touch slop, about 36), and counts from where the finger went
      // down, so the button follows the finger instead of trailing it.
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          gestureSettings: const DeviceGestureSettings(
            touchSlop: _dragTouchSlop,
          ),
        ),
        child: GestureDetector(
          dragStartBehavior: DragStartBehavior.down,
          onPanUpdate: (details) => _moveBy(details.delta),
          child: RepaintBoundary(
            child: Material(
              elevation: 4,
              borderRadius: DkRadius.lg,
              color: isFull
                  ? DkColors.success
                  : isRecording
                  ? DkColors.error
                  : DkColors.accent,
              child: InkWell(
                borderRadius: DkRadius.lg,
                onTap: isRecording ? _stopRecording : _openPanel,
                onLongPress: onLongPress == null
                    ? null
                    : () => onLongPress(context),
                child: SizedBox(
                  width: _buttonSize,
                  height: _buttonSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (isRecording)
                        _StopRecording(
                          elapsed: recorder.elapsed,
                          isFull: isFull,
                          isAboveBadge: isQaBuild,
                        )
                      else
                        const Icon(
                          Icons.bug_report_rounded,
                          size: DkIconSize.lg,
                          color: DkColors.gray900,
                        ),
                      // Always shown in a QA build, so no one mistakes it
                      // for a store build.
                      if (isQaBuild)
                        PositionedDirectional(
                          bottom: 0,
                          start: 0,
                          end: 0,
                          child: Semantics(
                            label: DebugQaBuild.badgeText,
                            child: const DecoratedBox(
                              key: DebugBugButton.qaBadgeKey,
                              decoration: BoxDecoration(
                                color: DkColors.warning,
                                borderRadius: BorderRadius.vertical(
                                  bottom: Radius.circular(12),
                                ),
                              ),
                              child: Text(
                                'QA',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: DkColors.gray900,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      // A crash no one has looked at yet.
                      if (DebugCrashStore.instance.unseenCount > 0)
                        const PositionedDirectional(
                          top: DkSpacing.space1,
                          end: DkSpacing.space1,
                          child: Icon(
                            Icons.circle,
                            key: ValueKey('debug-unseen-crash-badge'),
                            size: DkSpacing.space3,
                            color: DkColors.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A stop sign and the time recorded so far; a check once it is full.
class _StopRecording extends StatelessWidget {
  const _StopRecording({
    required this.elapsed,
    required this.isFull,
    required this.isAboveBadge,
  });

  final Duration elapsed;
  final bool isFull;

  /// Whether the "QA" badge covers the bottom of the button.
  final bool isAboveBadge;

  @override
  Widget build(BuildContext context) {
    final color = isFull ? DkColors.gray900 : DkColors.white;
    return Padding(
      padding: EdgeInsets.only(bottom: isAboveBadge ? DkSpacing.space3 : 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isFull ? Icons.check_rounded : Icons.stop_rounded,
            semanticLabel: isFull ? 'See the recording' : 'Stop recording',
            size: DkIconSize.sm,
            color: color,
          ),
          Text(
            isFull ? 'Full' : debugRecordingTime(elapsed),
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}
