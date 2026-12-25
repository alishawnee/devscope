import 'package:flutter/widgets.dart';

/// Where the widget of [context] (the tapped share button) is on the
/// screen, to anchor the share sheet to it on iPads and Macs; null when it
/// is not laid out.
Rect? debugShareOriginOf(BuildContext? context) {
  final renderObject = context?.findRenderObject();
  if (renderObject is! RenderBox || !renderObject.hasSize) return null;
  return renderObject.localToGlobal(Offset.zero) & renderObject.size;
}
