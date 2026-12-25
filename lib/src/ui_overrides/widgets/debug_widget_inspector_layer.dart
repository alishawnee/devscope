import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui_overrides/debug_widget_inspection.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// While on, a tap on [child] does not reach the app: it outlines the
/// widget under the finger and shows its type, the widgets around it, its
/// size, constraints, padding, text style and background. The banner's
/// Exit turns the inspector off.
class DebugWidgetInspectorLayer extends StatefulWidget {
  const DebugWidgetInspectorLayer({
    super.key,
    required this.child,
    required this.onExit,
  });

  final Widget child;
  final VoidCallback onExit;

  @override
  State<DebugWidgetInspectorLayer> createState() =>
      _DebugWidgetInspectorLayerState();
}

class _DebugWidgetInspectorLayerState extends State<DebugWidgetInspectorLayer> {
  final GlobalKey layerKey = GlobalKey(debugLabel: 'debugWidgetInspector');
  final GlobalKey appKey = GlobalKey(debugLabel: 'debugInspectedApp');
  DebugWidgetInspection? inspection;

  void inspectAt(Offset globalPosition) {
    final origin = layerKey.currentContext?.findRenderObject();
    final appBox = appKey.currentContext?.findRenderObject();
    if (origin is! RenderBox || appBox is! RenderBox) return;
    setState(() {
      inspection = inspectDebugWidgetAt(
        globalPosition,
        root: appBox,
        origin: origin,
        isExcluded: (widget) => widget is DebugWidgetInspectorPanel,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentInspection = inspection;
    return Stack(
      key: layerKey,
      textDirection: TextDirection.ltr,
      children: [
        RepaintBoundary(key: appKey, child: widget.child),
        // Catches every tap before the app does.
        Positioned.fill(
          child: DebugWidgetInspectorPanel(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => inspectAt(details.globalPosition),
            ),
          ),
        ),
        if (currentInspection != null)
          Positioned.fromRect(
            rect: currentInspection.rect,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const ValueKey('debug-inspected-widget-outline'),
                decoration: BoxDecoration(
                  color: DkColors.info.withValues(alpha: 0.15),
                  border: Border.all(color: DkColors.info, width: 2),
                ),
              ),
            ),
          ),
        Positioned(
          left: DkSpacing.space3,
          right: DkSpacing.space3,
          bottom: MediaQuery.paddingOf(context).bottom + DkSpacing.space3,
          child: DebugWidgetInspectorPanel(
            child: Theme(
              data: DkTheme.panel(),
              child: Material(
                color: DkColors.gray900.withValues(alpha: 0.95),
                borderRadius: DkRadius.lg,
                child: Padding(
                  padding: DkSpacing.space3.allInsets,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DkText(
                              currentInspection == null
                                  ? 'Tap a widget to inspect it'
                                  : currentInspection.widgetPath.isEmpty
                                  ? 'Widget'
                                  : currentInspection.widgetPath.first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: DkTextStyle.titleSm,
                            ),
                          ),
                          DkButton.secondary(
                            text: 'Exit',
                            size: DkButtonSize.small,
                            onPressed: widget.onExit,
                          ),
                        ],
                      ),
                      if (currentInspection != null) ...[
                        DkSpacing.verticalSpaceSm,
                        DkText(
                          currentInspection.widgetPath.join(' ‹ '),
                          color: DkTextColor.tertiary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DkTextStyle.caption,
                        ),
                        DkSpacing.verticalSpaceSm,
                        DebugKeyValueBlock(entries: currentInspection.details),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Marks the inspector's own widgets, which the inspection skips.
class DebugWidgetInspectorPanel extends StatelessWidget {
  const DebugWidgetInspectorPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
