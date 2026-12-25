import 'dart:async';

import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
import 'package:devscope/src/ui_overrides/widgets/debug_audit_banner.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Outlines in red every tappable area of [child] smaller than
/// [DebugUiOverrides.minimumTapTarget] (48 × 48), as Flutter's
/// `androidTapTargetGuideline` does in tests, and counts them in a banner.
/// It reads the semantics tree (turned on while the audit shows), twice a
/// second.
class DebugTapTargetAuditLayer extends StatefulWidget {
  const DebugTapTargetAuditLayer({
    super.key,
    required this.child,
    this.appScale = 1,
  });

  final Widget child;

  /// How much the app is shrunk to show a larger screen: its targets are
  /// that much smaller here than on that screen.
  final double appScale;

  @override
  State<DebugTapTargetAuditLayer> createState() =>
      _DebugTapTargetAuditLayerState();
}

class _DebugTapTargetAuditLayerState extends State<DebugTapTargetAuditLayer> {
  SemanticsHandle? semanticsHandle;
  Timer? refreshTimer;
  List<Rect> smallTargets = const [];

  @override
  void initState() {
    super.initState();
    semanticsHandle = SemanticsBinding.instance.ensureSemantics();
    refreshTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => refresh(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => refresh());
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    semanticsHandle?.dispose();
    super.dispose();
  }

  void refresh() {
    if (!mounted) return;
    final view = View.of(context);
    final found = findDebugSmallTapTargets(
      viewId: view.viewId,
      devicePixelRatio: view.devicePixelRatio,
      minimumSize: DebugUiOverrides.minimumTapTarget * widget.appScale,
    );
    if (!listEquals(found, smallTargets)) {
      setState(() => smallTargets = found);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        for (final target in smallTargets)
          Positioned.fromRect(
            rect: target,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('debug-small-tap-target'),
                decoration: BoxDecoration(
                  color: DkColors.error.withValues(alpha: 0.2),
                  border: Border.all(color: DkColors.error, width: 2),
                ),
              ),
            ),
          ),
        DebugAuditBanner(
          smallTargets.isEmpty
              ? 'Every tap target is at least 48 × 48'
              : '${smallTargets.length} tap '
                    '${smallTargets.length == 1 ? 'target is' : 'targets are'}'
                    ' smaller than 48 × 48',
        ),
      ],
    );
  }
}

/// The on-screen rectangles, in logical pixels, of every tappable semantics
/// node of the view smaller than [minimumSize] on a side.
List<Rect> findDebugSmallTapTargets({
  required int viewId,
  required double devicePixelRatio,
  double minimumSize = DebugUiOverrides.minimumTapTarget,
}) {
  RenderView? renderView;
  for (final candidate in RendererBinding.instance.renderViews) {
    if (candidate.flutterView.viewId == viewId) renderView = candidate;
  }
  final root = renderView?.owner?.semanticsOwner?.rootSemanticsNode;
  if (root == null) return const [];
  final screen = Offset.zero & (renderView!.size);
  Rect rectOf(SemanticsNode node, Matrix4 transform) {
    final physicalRect = MatrixUtils.transformRect(transform, node.rect);
    return Rect.fromLTRB(
      physicalRect.left / devicePixelRatio,
      physicalRect.top / devicePixelRatio,
      physicalRect.right / devicePixelRatio,
      physicalRect.bottom / devicePixelRatio,
    );
  }

  final found = <Rect>[];
  // [rows] and [columns]: the areas around the node that scroll sideways and
  // up or down, the screen included. A target at their edge may be scrolled
  // halfway out, so its size in that direction says nothing.
  void visit(
    SemanticsNode node,
    Matrix4 parentTransform,
    List<Rect> rows,
    List<Rect> columns,
  ) {
    final transform = parentTransform.clone();
    if (node.transform case final nodeTransform?) {
      transform.multiply(nodeTransform);
    }
    final data = node.getSemanticsData();
    final isTappable =
        data.hasAction(SemanticsAction.tap) ||
        data.hasAction(SemanticsAction.longPress);
    // Left out as Flutter's own guideline does: hidden targets (scrolled out
    // of view), links in a text, and parts of a larger target.
    final flags = data.flagsCollection;
    final isLeftOut =
        node.isInvisible ||
        node.isMergedIntoParent ||
        flags.isHidden ||
        flags.isLink;
    if (isTappable && !isLeftOut) {
      final rect = rectOf(node, transform);
      final isOnScreen = screen.overlaps(rect);
      // A little slack for rounding, as Flutter's own guideline allows.
      final isTooNarrow =
          rect.width < minimumSize - 0.5 &&
          !rows.any(
            (area) =>
                rect.left <= area.left + _edgeGap ||
                rect.right >= area.right - _edgeGap,
          );
      final isTooShort =
          rect.height < minimumSize - 0.5 &&
          !columns.any(
            (area) =>
                rect.top <= area.top + _edgeGap ||
                rect.bottom >= area.bottom - _edgeGap,
          );
      final isTooSmall = isTooNarrow || isTooShort;
      if (isOnScreen && isTooSmall) found.add(rect);
    }
    final scrollsSideways =
        data.hasAction(SemanticsAction.scrollLeft) ||
        data.hasAction(SemanticsAction.scrollRight);
    final scrollsUpOrDown =
        data.hasAction(SemanticsAction.scrollUp) ||
        data.hasAction(SemanticsAction.scrollDown);
    final childRows = [...rows, if (scrollsSideways) rectOf(node, transform)];
    final childColumns = [
      ...columns,
      if (scrollsUpOrDown) rectOf(node, transform),
    ];
    node.visitChildren((child) {
      visit(child, transform, childRows, childColumns);
      return true;
    });
  }

  visit(root, Matrix4.identity(), [screen], [screen]);
  return found;
}

/// How close to an edge, in logical pixels, a target counts as cut off.
const double _edgeGap = 0.001;
