import 'dart:async';

import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/shared/debug_build_safe_notifier.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_audit_banner.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Outlines every text of [child] that does not show whole (see
/// [findDebugCutTexts]), and counts them in a banner. Looks twice a second,
/// and not while the debug panel is open: its own texts are not the app's.
class DebugCutTextLayer extends StatefulWidget {
  const DebugCutTextLayer({
    super.key,
    required this.child,
    this.isBannerRaised = false,
  });

  final Widget child;

  /// Whether another audit's banner is shown below this one's.
  final bool isBannerRaised;

  @override
  State<DebugCutTextLayer> createState() => _DebugCutTextLayerState();
}

class _DebugCutTextLayerState extends State<DebugCutTextLayer> {
  final GlobalKey appKey = GlobalKey(debugLabel: 'debugCutTextApp');
  Timer? refreshTimer;
  bool isWaitingForFrame = false;
  List<Rect> cutTexts = const [];

  @override
  void initState() {
    super.initState();
    refreshTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => refreshWhenLaidOut(),
    );
    refreshAfterFrame();
    DebugPanelState.isOpen.addListener(rebuildOutsideBuild);
  }

  @override
  void dispose() {
    DebugPanelState.isOpen.removeListener(rebuildOutsideBuild);
    refreshTimer?.cancel();
    super.dispose();
  }

  /// The panel can close while routes are built.
  void rebuildOutsideBuild() => debugRunOutsideBuild(() {
    if (mounted) setState(() {});
  });

  /// A text can be measured only when nothing waits for layout: now with no
  /// frame to come, else after that frame. In the background no frame comes.
  void refreshWhenLaidOut() {
    final binding = WidgetsBinding.instance;
    if (!binding.framesEnabled) return;
    if (binding.hasScheduledFrame) {
      refreshAfterFrame();
    } else {
      refresh();
    }
  }

  void refreshAfterFrame() {
    if (isWaitingForFrame) return;
    isWaitingForFrame = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      isWaitingForFrame = false;
      refresh();
    });
  }

  void refresh() {
    if (!mounted || DebugPanelState.isOpen.value) return;
    final app = appKey.currentContext?.findRenderObject();
    if (app is! RenderBox || !app.hasSize) return;
    final found = findDebugCutTexts(app);
    if (!listEquals(found, cutTexts)) setState(() => cutTexts = found);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        KeyedSubtree(key: appKey, child: widget.child),
        if (!DebugPanelState.isOpen.value) ...[
          for (final rect in cutTexts)
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey('debug-cut-text'),
                  decoration: BoxDecoration(
                    color: DkColors.warning.withValues(alpha: 0.2),
                    border: Border.all(color: DkColors.warning, width: 2),
                  ),
                ),
              ),
            ),
          DebugAuditBanner(switch (cutTexts.length) {
            0 => 'No text is cut off here',
            1 => '1 text is cut off',
            final count => '$count texts are cut off',
          }, isRaised: widget.isBannerRaised),
        ],
      ],
    );
  }
}

/// The visible part, in [app]'s coordinates, of every text on screen that
/// does not show whole: ended with "…" or after its last allowed line,
/// larger than its own box, or running out of a row, a column or a stack
/// that has no room for it.
///
/// Icons are left out, and so are a text only scrolled partly out of view,
/// and one behind an open dialog, sheet or drawer.
/// It reads the laid out render tree, so it works in release builds too.
List<Rect> findDebugCutTexts(RenderBox app) {
  final found = <Rect>[];

  // [visibleArea]: what the clips above leave to see. [limits]: the boxes
  // the text has to stay inside. Both in [app]'s coordinates.
  void visit(
    RenderObject node,
    Matrix4 transform,
    Rect visibleArea,
    List<Rect> limits,
  ) {
    if (node is RenderBox && !node.hasSize) return;
    if (node is RenderParagraph && _hasWords(node)) {
      final rect = MatrixUtils.transformRect(
        transform,
        Offset.zero & node.size,
      );
      final isCut =
          node.didExceedMaxLines ||
          node.textSize.width > node.size.width + _slack ||
          node.textSize.height > node.size.height + _slack ||
          limits.any((limit) => !_holds(limit, rect));
      final visibleRect = rect.intersect(visibleArea);
      if (isCut && !visibleRect.isEmpty) found.add(visibleRect);
    }

    // The barrier of a dialog, a sheet, a drawer or a page: what was found
    // under it is not what the user looks at. Only under it: a page inside a
    // shell leaves the shell's texts.
    if (node is RenderBlockSemantics && node.blocking) {
      final barrier = MatrixUtils.transformRect(
        transform,
        Offset.zero & node.size,
      );
      found.removeWhere((rect) => _holds(barrier, rect));
    }

    // What scrolls, slides or grows may leave the boxes around it, and so
    // may a badge on a stack that lets it.
    final mayLeaveLimits =
        (node is RenderStack && node.clipBehavior == Clip.none) ||
        node is RenderAbstractViewport ||
        node is RenderTransform ||
        node is RenderFractionalTranslation;

    void visitChild(RenderObject child) {
      // An overlay's child is reached from the overlay that shows it.
      if (child.parent != node) return;
      final childTransform = transform.clone();
      node.applyPaintTransform(child, childTransform);
      final clip = node.describeApproximatePaintClip(child);
      final clipRect = clip == null
          ? null
          : MatrixUtils.transformRect(transform, clip);
      final childArea = clipRect == null
          ? visibleArea
          : visibleArea.intersect(clipRect);
      if (childArea.isEmpty) return;
      final limit = switch (node) {
        RenderFlex(:final size) => MatrixUtils.transformRect(
          transform,
          Offset.zero & size,
        ),
        RenderStack() => clipRect,
        _ => null,
      };
      visit(child, childTransform, childArea, [
        if (!mayLeaveLimits) ...limits,
        ?limit,
      ]);
    }

    // The children for semantics are the ones shown: not the pages below,
    // nor what is offstage or transparent. A text hidden from screen readers
    // is still on screen.
    if (node is RenderExcludeSemantics || node is RenderSemanticsAnnotations) {
      node.visitChildren(visitChild);
    } else {
      node.visitChildrenForSemantics(visitChild);
    }
  }

  visit(app, Matrix4.identity(), Offset.zero & app.size, const []);
  return found;
}

/// How far out a text may be, in logical pixels: rounding, not a cut.
const double _slack = 1;

bool _holds(Rect limit, Rect rect) {
  final area = limit.inflate(_slack);
  return rect.left >= area.left &&
      rect.top >= area.top &&
      rect.right <= area.right &&
      rect.bottom <= area.bottom;
}

/// Whether [paragraph] has anything to read: an icon is a paragraph too, of
/// one character from Unicode's private areas.
bool _hasWords(RenderParagraph paragraph) => paragraph.text
    .toPlainText(includeSemanticsLabels: false, includePlaceholders: false)
    .trim()
    .runes
    .any((rune) => !(rune >= 0xE000 && rune <= 0xF8FF) && rune < 0xF0000);
