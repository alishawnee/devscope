import 'package:devscope/src/ui_overrides/widgets/debug_screen_size_frame.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// What the widget inspector found under a tap.
@immutable
class DebugWidgetInspection {
  const DebugWidgetInspection({
    required this.rect,
    required this.widgetPath,
    required this.details,
  });

  /// Where the tapped widget is, in the inspector's coordinates.
  final Rect rect;

  /// The tapped widget, then the widgets around it, innermost first (the
  /// framework's private ones left out).
  final List<String> widgetPath;

  /// Size, constraints, padding, text style and decoration, when found.
  final Map<String, String> details;
}

/// The innermost widget of [root]'s subtree under [globalPosition],
/// skipping anything built under a widget [isExcluded] accepts. The
/// returned rectangle is in [origin]'s coordinates.
DebugWidgetInspection? inspectDebugWidgetAt(
  Offset globalPosition, {
  required RenderBox root,
  required RenderBox origin,
  bool Function(Widget widget)? isExcluded,
}) {
  final result = BoxHitTestResult();
  root.hitTest(result, position: root.globalToLocal(globalPosition));
  for (final entry in result.path) {
    final target = entry.target;
    if (target is! RenderBox || !target.hasSize || !target.attached) continue;
    final creator = target.debugCreator;
    if (creator is! DebugCreator) continue;
    final element = creator.element;
    if (_isUnder(element, isExcluded)) continue;
    return _inspect(element, target, origin);
  }
  return null;
}

bool _isUnder(Element element, bool Function(Widget widget)? isExcluded) {
  if (isExcluded == null) return false;
  if (isExcluded(element.widget)) return true;
  var isFound = false;
  element.visitAncestorElements((ancestor) {
    isFound = isExcluded(ancestor.widget);
    return !isFound;
  });
  return isFound;
}

DebugWidgetInspection _inspect(
  Element element,
  RenderBox renderBox,
  RenderBox origin,
) {
  final rect = MatrixUtils.transformRect(
    renderBox.getTransformTo(origin),
    Offset.zero & renderBox.size,
  );
  final position = renderBox.localToGlobal(
    Offset.zero,
    ancestor: _shownScreenOf(element) ?? origin,
  );
  final widgetPath = <String>[];
  EdgeInsetsGeometry? padding;
  TextStyle? textStyle;
  Decoration? decoration;
  void read(Widget widget) {
    final typeName = '${widget.runtimeType}';
    if (!typeName.startsWith('_') && widgetPath.length < _maxPathLength) {
      if (widgetPath.isEmpty || widgetPath.last != typeName) {
        widgetPath.add(typeName);
      }
    }
    switch (widget) {
      case Padding(padding: final widgetPadding):
        padding ??= widgetPadding;
      case Container(padding: final containerPadding?):
        padding ??= containerPadding;
      case Text(:final style):
        textStyle ??= style;
      case DecoratedBox(decoration: final widgetDecoration):
        decoration ??= widgetDecoration;
      default:
        break;
    }
  }

  read(element.widget);
  var depth = 0;
  element.visitAncestorElements((ancestor) {
    read(ancestor.widget);
    return ++depth < _maxAncestorDepth;
  });

  final sizeText =
      '${renderBox.size.width.toStringAsFixed(1)} × '
      '${renderBox.size.height.toStringAsFixed(1)}';
  final styleOfText = textStyle;
  return DebugWidgetInspection(
    rect: rect,
    widgetPath: widgetPath,
    details: {
      'Size': sizeText,
      'Position':
          '${position.dx.toStringAsFixed(1)}, '
          '${position.dy.toStringAsFixed(1)}',
      'Constraints': '${renderBox.constraints}',
      'Render object': '${renderBox.runtimeType}',
      if (padding case final foundPadding?) 'Padding': '$foundPadding',
      if (styleOfText != null)
        'Text style': [
          if (styleOfText.fontSize case final fontSize?) 'size $fontSize',
          if (styleOfText.fontWeight case final fontWeight?) '$fontWeight',
          if (styleOfText.color case final color?) _hexOf(color),
        ].join(', '),
      if (decoration case BoxDecoration(color: final color?))
        'Background': _hexOf(color),
      if (decoration case BoxDecoration(borderRadius: final radius?))
        'Corner radius': '$radius',
    },
  );
}

/// The other screen the app is laid out on, when there is one: a size and a
/// position are both measured there, however much it is shrunk.
RenderBox? _shownScreenOf(Element element) {
  RenderBox? screen;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is! DebugShownScreen) return true;
    if (ancestor.renderObject case final RenderBox box) screen = box;
    return false;
  });
  return screen;
}

const int _maxPathLength = 8;
const int _maxAncestorDepth = 60;

String _hexOf(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
