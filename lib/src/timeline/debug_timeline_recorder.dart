import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/errors/debug_error_entry.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/performance/leaks/debug_closed_pages.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_event.dart';
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:talker_flutter/talker_flutter.dart';

/// Feeds the [DebugTimeline] with taps, errors and app state changes. Screen
/// changes come from [DebugTimelineNavigatorObserver] (add it to the app's
/// router) and calls from the network capture interceptor.
///
/// Taps inside the debug panel and on the bug button are left out.
class DebugTimelineRecorder {
  DebugTimelineRecorder({DebugTimeline? timeline})
    : _timeline = timeline ?? DebugTimeline.instance;

  static final DebugTimelineRecorder instance = DebugTimelineRecorder();

  final DebugTimeline _timeline;
  final Map<int, Offset> _pointerDownPositions = {};
  StreamSubscription<TalkerData>? _talkerSubscription;
  AppLifecycleListener? _lifecycleListener;
  bool _isStarted = false;

  void start({required Talker talker}) {
    if (_isStarted) return;
    _isStarted = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(handlePointerEvent);
    _lifecycleListener = AppLifecycleListener(
      onStateChange: (state) => _timeline.record(
        DebugTimelineEventKind.lifecycle,
        'App ${state.name}',
      ),
    );
    _talkerSubscription = talker.stream.listen(_recordIfError);
  }

  /// Whether it follows taps, the app's lifecycle and logged errors now.
  @visibleForTesting
  bool get isStarted => _isStarted;

  void stop() {
    if (!_isStarted) return;
    _isStarted = false;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(handlePointerEvent);
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    unawaited(_talkerSubscription?.cancel());
    _talkerSubscription = null;
    _pointerDownPositions.clear();
  }

  @visibleForTesting
  void handlePointerEvent(PointerEvent event) {
    switch (event) {
      case PointerDownEvent():
        _pointerDownPositions[event.pointer] = event.position;
      case PointerUpEvent():
        final downPosition = _pointerDownPositions.remove(event.pointer);
        if (downPosition == null) return;
        // A drag or a scroll is not a tap.
        if ((event.position - downPosition).distance > kTouchSlop) return;
        if (DebugPanelState.isOpen.value) return;
        _recordTap(event.position, event.viewId);
      case PointerCancelEvent():
        _pointerDownPositions.remove(event.pointer);
      default:
        break;
    }
  }

  void _recordTap(Offset position, int viewId) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, position, viewId);
    final label = describeDebugTapTarget(
      result,
      includesText: DebugKitRuntime.config.recordsTapLabels,
    );
    if (label == null) return;
    _timeline.record(DebugTimelineEventKind.tap, 'Tap: $label');
  }

  void _recordIfError(TalkerData data) {
    if (DebugErrorEntry.kindOf(data) == null) return;
    final error = data.error ?? data.exception;
    _timeline.record(
      DebugTimelineEventKind.error,
      data.message ?? '${error ?? 'Error'}',
      detail: error == null ? null : '${error.runtimeType}',
    );
  }
}

/// Names what a tap hit, from the widgets under it. Null when the tap was on
/// the bug button, or on nothing the app built.
///
/// A button is named by its text (the app's own copy: "Continue"), else its
/// tooltip. Any other control (a list row, a card, a gesture area) is named
/// by its tooltip, else its type, never by the text inside it: a row's text
/// is often the customer's data (a name, an amount) that masking cannot
/// recognise, and the timeline goes into every bug report.
///
/// A label that could spell a PIN (a keypad key such as `7`, `*` or `00`, or
/// any single character) is replaced by the control's type, and so is every
/// label while the focused text field hides what is typed (`obscureText`).
///
/// With [includesText] false, a tap is named by the control's type only.
String? describeDebugTapTarget(
  HitTestResult result, {
  bool includesText = true,
}) {
  final leafElement = _tappedElement(result);
  if (leafElement == null) return null;

  // The tapped widget, then its ancestors, nearest first.
  final chain = [leafElement];
  leafElement.visitAncestorElements((ancestor) {
    chain.add(ancestor);
    return chain.length <= _maxAncestorDepth;
  });
  if (chain.any((element) => element.widget is DebugPanelOverlayWidget)) {
    return null;
  }

  final tappableIndex = chain.indexWhere(
    (element) => _isTappable(element.widget),
  );
  final tappableElement = tappableIndex < 0 ? null : chain[tappableIndex];
  // A button draws its own gesture detector: name the button, not it.
  final namedControlElement = tappableIndex < 0
      ? null
      : chain
            .skip(tappableIndex)
            .take(_maxDepthToNamedControl)
            .where((element) => _isNamedControl(element.widget))
            .firstOrNull;
  final tooltipMessage = chain
      .map((element) => element.widget)
      .whereType<Tooltip>()
      .map((tooltip) => tooltip.message)
      .nonNulls
      .firstOrNull;
  final semanticsLabel = chain
      .map((element) => element.widget)
      .whereType<Semantics>()
      .map((semantics) => semantics.properties.label)
      .nonNulls
      .firstOrNull;

  final control = namedControlElement ?? tappableElement;
  final typeName = control == null ? null : '${control.widget.runtimeType}';
  if (!includesText || _isObscuredFieldFocused()) return typeName;
  final isButton = control != null && _isButton(control.widget);
  final text = isButton ? _firstTextUnder(control) : null;
  final label =
      text ?? tooltipMessage ?? (isButton ? semanticsLabel : null) ?? typeName;
  if (label == null || label.trim().isEmpty) return null;
  if (_isKeypadLabel(label)) return typeName;
  return label;
}

/// The element that drew the topmost thing [result] hit.
Element? _tappedElement(HitTestResult result) {
  final targets = <RenderObject, int>{};
  for (final (index, entry) in result.path.indexed) {
    final target = entry.target;
    if (target is! RenderObject) continue;
    final creator = target.debugCreator;
    if (creator is DebugCreator) return creator.element;
    targets.putIfAbsent(target, () => index);
  }
  if (targets.isEmpty) return null;

  // Flutter sets debugCreator in debug builds only. In a QA build the
  // element is looked for in the tree, once per tap.
  Element? nearest;
  var nearestIndex = result.path.length;
  final stack = [?WidgetsBinding.instance.rootElement];
  while (stack.isNotEmpty && nearestIndex > 0) {
    final element = stack.removeLast();
    if (element is RenderObjectElement) {
      final index = targets[element.renderObject];
      if (index != null && index < nearestIndex) {
        nearest = element;
        nearestIndex = index;
      }
    }
    element.visitChildren(stack.add);
  }
  return nearest;
}

/// A keypad key: up to three digits, spaces, `*`, `#` or `+`, or a phone
/// keypad's digit with its letters (`2 ABC`, `7\nPQRS`).
final RegExp _keypadLabelPattern = RegExp(
  r'^(?:[\d\s*#+]{1,3}|\d\s+[A-Z]{3,4})$',
);

/// Whether [label] could be a key of a PIN pad: its taps would spell the
/// PIN on the timeline.
bool _isKeypadLabel(String label) {
  final trimmed = label.trim();
  return trimmed.runes.length == 1 || _keypadLabelPattern.hasMatch(trimmed);
}

/// Whether the focused text field hides what is typed (a password or PIN
/// field): taps are then named by type only.
bool _isObscuredFieldFocused() {
  final context = FocusManager.instance.primaryFocus?.context;
  final field = context?.findAncestorWidgetOfExactType<EditableText>();
  return field?.obscureText ?? false;
}

const int _maxAncestorDepth = 200;
const int _maxVisitedDescendants = 300;

const int _maxDepthToNamedControl = 40;

bool _isNamedControl(Widget widget) =>
    widget is ButtonStyleButton ||
    widget is IconButton ||
    widget is FloatingActionButton ||
    widget is ListTile ||
    widget is Checkbox ||
    widget is Switch ||
    widget is Radio;

/// Controls whose text is the app's own copy, never the customer's data.
bool _isButton(Widget widget) =>
    widget is ButtonStyleButton || widget is FloatingActionButton;

bool _isTappable(Widget widget) =>
    widget is GestureDetector ||
    widget is InkResponse ||
    _isNamedControl(widget);

String? _firstTextUnder(Element root) {
  // Depth first, in reading order: an explicit stack, children pushed in
  // reverse so the first child is looked at first.
  final stack = [root];
  for (
    var visited = 0;
    stack.isNotEmpty && visited <= _maxVisitedDescendants;
    visited++
  ) {
    final element = stack.removeLast();
    final widget = element.widget;
    // An icon is drawn as a text glyph: it is not a label.
    if (widget is Icon || widget is ImageIcon) continue;
    final text = switch (widget) {
      Text(:final data, :final textSpan) => data ?? textSpan?.toPlainText(),
      RichText(:final text) => text.toPlainText(),
      _ => null,
    };
    if (text != null && text.trim().isNotEmpty) return text;
    final children = <Element>[];
    element.visitChildElements(children.add);
    stack.addAll(children.reversed);
  }
  return null;
}

/// Records each screen change on the [DebugTimeline]. Add it to the app's
/// navigator (for go_router: `GoRouter(observers: [...])`). The debug
/// panel's own pages are left out.
class DebugTimelineNavigatorObserver extends NavigatorObserver {
  DebugTimelineNavigatorObserver({DebugTimeline? timeline})
    : _timeline = timeline ?? DebugTimeline.instance;

  final DebugTimeline _timeline;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _record('Open', route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _record('Back from', route, to: previousRoute);
    DebugClosedPages.instance.recordClosed(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute != null) _record('Replace with', newRoute);
    if (oldRoute != null) DebugClosedPages.instance.recordClosed(oldRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _record('Remove', route);
    DebugClosedPages.instance.recordClosed(route);
  }

  void _record(String action, Route<dynamic> route, {Route<dynamic>? to}) {
    final name = debugRouteNameOf(route);
    if (name == null || DebugPanelState.isPanelRoute(name)) return;
    final toName = to == null ? null : debugRouteNameOf(to);
    _timeline.record(
      DebugTimelineEventKind.screen,
      '$action $name',
      detail: toName == null ? null : 'to $toName',
    );
  }
}

/// A route's name for the timeline: its settings name, else its type
/// (dialogs, sheets and pages pushed without a name). Popup and menu
/// routes without a name are left out.
String? debugRouteNameOf(Route<dynamic> route) {
  final name = route.settings.name;
  if (name != null && name.isNotEmpty) return name;
  if (route is PopupRoute) return null;
  return '${route.runtimeType}';
}
