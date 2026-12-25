import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/performance/leaks/debug_flutter_widgets.dart';
import 'package:devscope/src/performance/leaks/debug_garbage_collector.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoPageScaffold;
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A closed page, or widgets of it, still in memory.
@immutable
class DebugRetainedPage {
  const DebugRetainedPage({
    required this.name,
    required this.routeNames,
    required this.widgetNames,
    required this.closeCount,
    this.isUnnamed = false,
    required this.lastClosedAt,
  });

  /// `CheckoutPage`; when only a part of the page stayed, the outermost
  /// widget of that part.
  final String name;

  /// The routes it was on: `/checkout`.
  final Set<String> routeNames;

  /// The app's other stateful widgets that stayed with it. A kept
  /// `BuildContext` keeps the whole page, so any of them can be the cause.
  final Set<String> widgetNames;

  /// How many times it was closed and stayed. A leak adds one each time.
  final int closeCount;
  final DateTime lastClosedAt;

  /// Whether these are pages without a name nor a widget of their own: maybe
  /// different ones.
  final bool isUnnamed;

  /// Whether that is sure: Flutter itself can keep the last page a while.
  bool get isLeak => closeCount > 1 && !isUnnamed;
}

/// Finds the pages that stay in memory once closed: something still holds
/// their state, or their `BuildContext`, such as a listener, a timer or a
/// stream subscription never cancelled.
///
/// Told of each closed route by `DevScope.navigatorObserver()`, it keeps
/// weak references only, which keep nothing in memory themselves, to the
/// page and the app's stateful widgets on it. [check] then sees which are
/// still there.
class DebugClosedPages {
  DebugClosedPages({
    this.capacity = 300,
    this._collectGarbage = collectDebugGarbage,
    this._clock = DateTime.now,
  });

  static final DebugClosedPages instance = DebugClosedPages();

  /// On the web nothing tells when memory was freed.
  static bool get isSupported => !kIsWeb;

  /// The most widgets followed on one page, the outermost first.
  static const int maxWidgetsPerPage = 200;

  /// The closed pages followed at most: the ones that left the memory go
  /// first, then the oldest.
  final int capacity;
  final Future<bool> Function() _collectGarbage;
  final DateTime Function() _clock;
  final List<_ClosedPage> _closed = [];
  int _closedPageCount = 0;

  /// The routes and widgets already followed, so that none counts twice: a
  /// navigator can have two observers, and a page can close inside another
  /// that closes with it. Keeps nothing in memory itself.
  Expando<bool> _seen = Expando();

  /// The pages closed since the start, without the dialogs, sheets and menus:
  /// those are followed too, but are not pages.
  int get closedPageCount => _closedPageCount;

  /// Whether there is anything to check.
  bool get hasClosed => _closedPageCount > 0 || _closed.isNotEmpty;

  /// Follows the widgets of [route], which is closing: they are still there.
  void recordClosed(Route<dynamic> route) {
    if (!DebugKit.isEnabled ||
        !isSupported ||
        !DebugKitRuntime.isEnabled ||
        DebugKitRuntime.isHidden(DebugBuiltInModuleIds.performance) ||
        route is! ModalRoute ||
        (_seen[route] ?? false)) {
      return;
    }
    final root = route.subtreeContext;
    if (root is! Element) return;
    final found = <StatefulElement>[];
    final stack = <Element>[root];
    while (stack.isNotEmpty) {
      final element = stack.removeLast();
      final widget = element.widget;
      // The panel's own page.
      if (widget is DebugPanelShell) return;
      if (element is StatefulElement &&
          !isDebugFlutterWidget(widget) &&
          // Flutter's and the packages' inner widgets.
          !'${widget.runtimeType}'.startsWith('_') &&
          !(_seen[element] ?? false)) {
        found.add(element);
      }
      element.visitChildren(stack.add);
    }
    _seen[route] = true;
    if (route is! PopupRoute) _closedPageCount++;
    final type = _pageTypeOf(root);
    final routeName = _nameOf(route);
    // A menu: nothing of the app to name it by.
    if (route is PopupRoute &&
        found.isEmpty &&
        type == null &&
        routeName == null) {
      return;
    }
    _closed.add(
      _ClosedPage(
        type: type,
        routeName: routeName,
        closedAt: _clock(),
        root: WeakReference(root),
        widgets: [
          for (final element in found.take(maxWidgetsPerPage))
            _ClosedWidget(
              type: element.widget.runtimeType,
              state: WeakReference(element.state),
              element: WeakReference(element),
            ),
        ],
      ),
    );
    for (final element in found) {
      _seen[element] = true;
    }
    if (_closed.length > capacity) _makeRoom();
  }

  /// The type of the page's own widget: the first of the app's under [root]
  /// that is not a wrapper, down to where the page branches. Null when the
  /// route builds a `Scaffold` or another widget of Flutter's itself.
  static Type? _pageTypeOf(Element root) {
    Element? element = root;
    while (element != null) {
      final widget = element.widget;
      if (widget is Scaffold || widget is CupertinoPageScaffold) return null;
      if ((widget is StatelessWidget || widget is StatefulWidget) &&
          !isDebugFlutterWidget(widget) &&
          !'${widget.runtimeType}'.startsWith('_') &&
          !_isWrapper(widget.runtimeType)) {
        return widget.runtimeType;
      }
      Element? onlyChild;
      var childCount = 0;
      element.visitChildren((child) {
        onlyChild = child;
        childCount++;
      });
      element = childCount == 1 ? onlyChild : null;
    }
    return null;
  }

  /// What packages and apps put around a page: `MultiBlocProvider`,
  /// `Consumer<Cart>`, `KeyboardDismisser`. Two pages can share one.
  static bool _isWrapper(Type type) => _wrapperName.hasMatch('$type');

  static final RegExp _wrapperName = RegExp(
    '(Provider|Providers|Listener|Consumer|Builder|Selector|Scope|Observer|'
    r'Detector|Dismisser|Wrapper|Obx|GetX)(<.*)?$',
  );

  /// Down to three quarters, so that not every page closed after that has to.
  void _makeRoom() {
    _closed.removeWhere((page) => page.isGone);
    if (_closed.length > capacity) {
      _closed.removeRange(0, _closed.length - capacity * 3 ~/ 4);
    }
  }

  /// The route's name, masked as on the Timeline: it can hold a phone number.
  static String? _nameOf(Route<dynamic> route) {
    final name = route.settings.name;
    if (name == null || name.isEmpty) return null;
    return SensitiveDataRedactor.standard.truncateAndMask(name);
  }

  /// The closed pages still in memory once Dart has freed the rest, the ones
  /// that stayed the most times first; null when it did not free any in time.
  Future<List<DebugRetainedPage>?> check() async {
    if (!await _collectGarbage()) return null;
    _closed.removeWhere((page) => page.isGone);
    // By type and not by its name: two libraries can each have a page of the
    // same name.
    final groups = <Object, List<(_ClosedPage, List<Type>)>>{};
    for (final page in _closed) {
      // Has not finished closing.
      if (page.root.target?.mounted ?? false) continue;
      final kept = page.retainedTypes;
      final isWhole = page.root.target != null;
      if (kept.isEmpty && !isWhole) continue;
      final part = kept.where((type) => !_isWrapper(type)).firstOrNull;
      final key = isWhole
          ? page.type ?? page.routeName ?? part ?? _unnamed
          : part ?? page.routeName ?? kept.first;
      groups.putIfAbsent(key, () => []).add((page, kept));
    }
    return [
      for (final MapEntry(:key, value: closings) in groups.entries)
        DebugRetainedPage(
          name: '$key',
          isUnnamed: key == _unnamed,
          routeNames: {
            for (final (page, _) in closings)
              if (page.routeName case final name? when name != key) name,
          },
          widgetNames: {
            for (final (_, kept) in closings)
              for (final type in kept)
                if (type != key) '$type',
          },
          closeCount: closings.length,
          lastClosedAt: closings.last.$1.closedAt,
        ),
    ]..sort((a, b) {
      final byCount = b.closeCount.compareTo(a.closeCount);
      return byCount != 0 ? byCount : b.lastClosedAt.compareTo(a.lastClosedAt);
    });
  }

  /// Pages that nothing tells apart.
  static const String _unnamed = 'Pages without a name';

  void clear() {
    _closed.clear();
    _seen = Expando();
    _closedPageCount = 0;
  }
}

/// One closing of a page.
class _ClosedPage {
  const _ClosedPage({
    required this.type,
    required this.routeName,
    required this.closedAt,
    required this.root,
    required this.widgets,
  });

  final Type? type;
  final String? routeName;
  final DateTime closedAt;

  /// Stays with any `BuildContext` of the page: each holds the ones above it.
  final WeakReference<Element> root;

  /// The outermost first.
  final List<_ClosedWidget> widgets;

  bool get isGone =>
      root.target == null && widgets.every((widget) => widget.isGone);

  List<Type> get retainedTypes => [
    for (final widget in widgets)
      if (!widget.isGone && !widget.isMounted) widget.type,
  ];
}

class _ClosedWidget {
  const _ClosedWidget({
    required this.type,
    required this.state,
    required this.element,
  });

  final Type type;
  final WeakReference<State> state;

  /// What a kept `BuildContext` holds, with or without the state.
  final WeakReference<Element> element;

  bool get isGone => state.target == null && element.target == null;

  /// Moved to another page with a `GlobalKey`.
  bool get isMounted =>
      (state.target?.mounted ?? false) || (element.target?.mounted ?? false);
}
