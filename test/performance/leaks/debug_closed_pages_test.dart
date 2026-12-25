import 'package:devscope/devscope.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/performance/leaks/debug_closed_pages.dart';
import 'package:devscope/src/performance/leaks/debug_closed_pages_screen.dart';
import 'package:devscope/src/performance/leaks/debug_garbage_collector.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';
import 'same_name_page.dart' as other;

/// Keeps what it is given, as a listener never removed does.
final List<Object> _holder = [];

class _Observer extends NavigatorObserver {
  _Observer(this.pages);

  final DebugClosedPages pages;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      pages.recordClosed(route);
}

class LeakyPage extends StatefulWidget {
  const LeakyPage({super.key});

  @override
  State<LeakyPage> createState() => _LeakyPageState();
}

class _LeakyPageState extends State<LeakyPage> {
  @override
  void initState() {
    super.initState();
    _holder.add(this);
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('leaky'));
}

class ContextPage extends StatefulWidget {
  const ContextPage({super.key});

  @override
  State<ContextPage> createState() => _ContextPageState();
}

class _ContextPageState extends State<ContextPage> {
  @override
  void initState() {
    super.initState();
    _holder.add(context);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Rows that leak, on one page.
class RowsPage extends StatelessWidget {
  const RowsPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const Column(children: [ContextPage(), ContextPage(), ContextPage()]);
}

class StatelessLeakyPage extends StatelessWidget {
  const StatelessLeakyPage({super.key});

  @override
  Widget build(BuildContext context) {
    _holder.add(context);
    return const Scaffold(body: Text('leaky'));
  }
}

/// Around two different pages, as `MultiBlocProvider` is.
class AppProvider extends StatelessWidget {
  const AppProvider({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class PlainPage extends StatefulWidget {
  const PlainPage({super.key});

  @override
  State<PlainPage> createState() => _PlainPageState();
}

class _PlainPageState extends State<PlainPage> {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class FormPage extends StatefulWidget {
  const FormPage({super.key});

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Form')),
    body: Form(
      child: ListView(
        children: [
          TextFormField(),
          const TextField(),
          Checkbox(value: true, onChanged: (value) {}),
          Switch(value: true, onChanged: (value) {}),
          Slider(value: 0.5, onChanged: (value) {}),
          TextButton(onPressed: () {}, child: const Text('Send')),
          IconButton(onPressed: () {}, icon: const Icon(Icons.add)),
          DropdownButton<int>(items: const [], onChanged: (value) {}),
          ValueListenableBuilder(
            valueListenable: ValueNotifier(1),
            builder: (context, value, child) => Text('$value'),
          ),
          const ExpansionTile(title: Text('More')),
        ],
      ),
    ),
  );
}

WeakReference<Object> _dropped() => WeakReference(List.filled(10, 'a'));

void main() {
  late DebugClosedPages pages;
  late GlobalKey<NavigatorState> navigatorKey;

  setUp(() {
    pages = DebugClosedPages(clock: () => DateTime(2026, 12, 25, 10, 30, 15));
    navigatorKey = GlobalKey();
  });

  tearDown(() {
    _holder.clear();
    DebugKitRuntime.isEnabledOverride = null;
    DevScope.reset();
  });

  // Frees the memory for real.
  Future<List<DebugRetainedPage>?> check(WidgetTester tester) =>
      tester.runAsync<List<DebugRetainedPage>?>(pages.check);

  Future<void> pumpApp(WidgetTester tester, {int observers = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [
            for (var i = 0; i < observers; i++) _Observer(pages),
          ],
          home: const SizedBox.shrink(),
        ),
      );

  Future<void> openAndClose(
    WidgetTester tester,
    Widget page, {
    String? name,
  }) async {
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: name),
        builder: (context) => page,
      ),
    );
    await tester.pumpAndSettle();
    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
  }

  group('DebugClosedPages finds the pages that stay in memory', () {
    testWidgets('should count the closings of a page whose state is held', (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester);
      await openAndClose(tester, const LeakyPage());
      await openAndClose(tester, const LeakyPage());

      // Act
      final retained = await check(tester);

      // Assert: the page alone, not the Scaffold on it.
      expect(retained!.single.name, 'LeakyPage');
      expect(retained.single.closeCount, 2);
      expect(retained.single.isLeak, isTrue);
      expect(pages.closedPageCount, 2);
    });

    testWidgets('should not be sure of a leak from a single closing', (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester);
      await openAndClose(tester, const LeakyPage());

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.single.isLeak, isFalse);
    });

    testWidgets('should find a page whose BuildContext is held', (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester);
      await openAndClose(tester, const ContextPage());
      await openAndClose(tester, const ContextPage());

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.single.name, 'ContextPage');
      expect(retained.single.closeCount, 2);
    });

    testWidgets('should count a page closed once as one, whatever its rows', (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester);
      await openAndClose(tester, const RowsPage(), name: '/rows');

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.single.name, 'RowsPage');
      expect(retained.single.widgetNames, {'ContextPage'});
      expect(retained.single.closeCount, 1);
      expect(retained.single.isLeak, isFalse);
      expect(retained.single.routeNames, {'/rows'});
    });

    testWidgets("should leave out Flutter's own widgets", (tester) async {
      // Arrange
      await pumpApp(tester);
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (context) => const FormPage()),
      );
      await tester.pumpAndSettle();
      // All of them stay in memory, Flutter's too.
      _holder.addAll(tester.allElements);
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.map((page) => page.name), ['FormPage']);
    });

    testWidgets('should not call a page nothing holds a leak', (tester) async {
      // Arrange
      await pumpApp(tester);
      for (var i = 0; i < 3; i++) {
        await openAndClose(tester, const PlainPage());
      }

      // Act
      final retained = await check(tester);

      // Assert: Flutter can keep the last one.
      expect(retained!.any((page) => page.isLeak), isFalse);
    });

    testWidgets('should find a page without state', (tester) async {
      // Arrange
      await pumpApp(tester);
      await openAndClose(tester, const StatelessLeakyPage());
      await openAndClose(tester, const StatelessLeakyPage());

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.single.name, 'StatelessLeakyPage');
      expect(retained.single.closeCount, 2);
    });

    testWidgets('should keep two pages of the same name apart', (tester) async {
      // Arrange
      await pumpApp(tester);
      await openAndClose(tester, const LeakyPage());
      await openAndClose(tester, other.LeakyPage(holder: _holder));

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.map((page) => page.name), ['LeakyPage', 'LeakyPage']);
      expect(retained.any((page) => page.isLeak), isFalse);
    });

    testWidgets('should drop what left the memory before an old leak', (
      tester,
    ) async {
      // Arrange
      pages = DebugClosedPages(capacity: 5);
      await pumpApp(tester);
      await openAndClose(tester, const LeakyPage());
      for (var i = 0; i < 4; i++) {
        await openAndClose(tester, const PlainPage());
      }
      await tester.runAsync(collectDebugGarbage);

      // Act
      await openAndClose(tester, const PlainPage());

      // Assert
      final retained = await check(tester);
      expect(retained!.map((page) => page.name), contains('LeakyPage'));
    });

    testWidgets('should name a page by itself, not by what is around it', (
      tester,
    ) async {
      // Arrange
      Widget wrap(Widget page) => AppProvider(
        child: GestureDetector(onTap: () {}, child: page),
      );
      await pumpApp(tester);
      await openAndClose(tester, wrap(const ContextPage()));
      await openAndClose(tester, wrap(const StatelessLeakyPage()));

      // Act
      final retained = await check(tester);

      // Assert
      expect(
        retained!.map((page) => page.name),
        unorderedEquals(['ContextPage', 'StatelessLeakyPage']),
      );
      expect(retained.any((page) => page.isLeak), isFalse);
    });

    testWidgets('should not call pages nothing tells apart a leak', (
      tester,
    ) async {
      // Arrange
      Widget inline() => Scaffold(
        body: Builder(
          builder: (context) {
            _holder.add(context);
            return const SizedBox.shrink();
          },
        ),
      );
      await pumpApp(tester);
      await openAndClose(tester, inline());
      await openAndClose(tester, inline());

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.single.isUnnamed, isTrue);
      expect(retained.single.closeCount, 2);
      expect(retained.single.isLeak, isFalse);
    });

    testWidgets('should keep two dialogs apart', (tester) async {
      // Arrange
      await pumpApp(tester);
      for (final dialog in const [ContextPage(), StatelessLeakyPage()]) {
        navigatorKey.currentState!.push(
          DialogRoute<void>(
            context: navigatorKey.currentContext!,
            builder: (context) => dialog,
          ),
        );
        await tester.pumpAndSettle();
        navigatorKey.currentState!.pop();
        await tester.pumpAndSettle();
      }

      // Act
      final retained = await check(tester);

      // Assert
      expect(
        retained!.map((page) => page.name),
        unorderedEquals(['ContextPage', 'StatelessLeakyPage']),
      );
    });

    testWidgets('should follow a dialog without counting it as a page', (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester);
      navigatorKey.currentState!.push(
        DialogRoute<void>(
          context: navigatorKey.currentContext!,
          builder: (context) => const LeakyPage(),
        ),
      );
      await tester.pumpAndSettle();
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      // Act
      final retained = await check(tester);

      // Assert
      expect(pages.closedPageCount, 0);
      expect(pages.hasClosed, isTrue);
      expect(retained!.single.name, 'LeakyPage');
    });

    testWidgets("should mask a phone number in the page's name", (
      tester,
    ) async {
      // Arrange
      await pumpApp(tester);
      await openAndClose(
        tester,
        const LeakyPage(),
        name: '/transfer/+9647701234567',
      );

      // Act
      final retained = await check(tester);

      // Assert
      expect(
        retained!.single.routeNames.single,
        isNot(contains('+9647701234567')),
      );
    });

    testWidgets('should count a page once with two observers', (tester) async {
      // Arrange
      await pumpApp(tester, observers: 2);
      await openAndClose(tester, const LeakyPage());

      // Act
      final retained = await check(tester);

      // Assert
      expect(retained!.single.closeCount, 1);
      expect(pages.closedPageCount, 1);
    });

    testWidgets('should leave out a page still closing', (tester) async {
      // Arrange
      await pumpApp(tester);
      navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (context) => const LeakyPage()),
      );
      await tester.pumpAndSettle();
      navigatorKey.currentState!.pop();
      await tester.pump();

      // Act
      final retained = await check(tester);
      await tester.pumpAndSettle();

      // Assert
      expect(retained, isEmpty);
    });

    testWidgets("should leave out the panel's own pages", (tester) async {
      // Arrange
      await pumpApp(tester);

      // Act
      await openAndClose(tester, const DebugPanelShell(child: LeakyPage()));

      // Assert
      expect(pages.closedPageCount, 0);
      expect(await check(tester), isEmpty);
    });

    testWidgets('should say nothing when no memory was freed', (tester) async {
      // Arrange
      pages = DebugClosedPages(collectGarbage: () async => false);
      await pumpApp(tester);
      await openAndClose(tester, const LeakyPage());

      // Act & Assert
      expect(await check(tester), isNull);
    });

    testWidgets('should not follow pages when the kit is off', (tester) async {
      // Arrange
      DebugKitRuntime.isEnabledOverride = false;
      await pumpApp(tester);

      // Act
      await openAndClose(tester, const LeakyPage());

      // Assert
      expect(pages.closedPageCount, 0);
    });

    testWidgets('should not follow pages when the tool is hidden', (
      tester,
    ) async {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          hiddenModuleIds: const {'performance'},
        ),
      );
      await pumpApp(tester);

      // Act
      await openAndClose(tester, const LeakyPage());

      // Assert
      expect(pages.closedPageCount, 0);
    });

    testWidgets("should be told by the kit's observer, replaced pages too", (
      tester,
    ) async {
      // Arrange
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [DevScope.navigatorObserver()],
          home: const LeakyPage(),
        ),
      );

      // Act
      navigatorKey.currentState!.pushReplacement(
        MaterialPageRoute<void>(builder: (context) => const LeakyPage()),
      );
      await tester.pumpAndSettle();
      await openAndClose(tester, const LeakyPage());

      // Assert
      expect(DebugClosedPages.instance.closedPageCount, 2);
      DevScope.reset();
      expect(DebugClosedPages.instance.closedPageCount, 0);
    });
  });

  test('should make Dart free what nothing uses', () async {
    // Arrange
    final dropped = _dropped();

    // Act
    final hasFreed = await collectDebugGarbage();

    // Assert
    expect(hasFreed, isTrue);
    expect(dropped.target, isNull);
  });

  group('DebugClosedPagesScreen', () {
    Future<void> checkOnScreen(
      WidgetTester tester,
      List<DebugRetainedPage>? result, {
      int closedPageCount = 1,
    }) async {
      await tester.pumpWidget(
        TestApp(
          home: DebugClosedPagesScreen(
            closedPages: _FakeClosedPages(result, closedPageCount),
          ),
        ),
      );
      await tester.tap(find.text('Check the memory'));
      await tester.pumpAndSettle();
    }

    testWidgets('should show a leak, and what stayed with it', (tester) async {
      // Arrange & Act
      await checkOnScreen(tester, [
        DebugRetainedPage(
          name: 'LeakyPage',
          routeNames: const {'/leaky'},
          widgetNames: const {'OrderRow', 'OrderTotal'},
          closeCount: 2,
          lastClosedAt: DateTime(2026, 12, 25, 10, 30, 15),
        ),
      ]);

      // Assert
      expect(find.text('LeakyPage'), findsOneWidget);
      expect(find.textContaining('after 2 closings'), findsOneWidget);
      expect(find.textContaining('Route: /leaky'), findsOneWidget);
      expect(
        find.textContaining('Stayed with it: OrderRow, OrderTotal'),
        findsOneWidget,
      );
    });

    testWidgets('should say when nothing stayed', (tester) async {
      // Arrange & Act
      await checkOnScreen(tester, const []);

      // Assert
      expect(find.text('Every closed page left the memory.'), findsOneWidget);
    });

    testWidgets('should say when the check could not be done', (tester) async {
      // Arrange & Act
      await checkOnScreen(tester, null);

      // Assert
      expect(find.textContaining('nothing can be said'), findsOneWidget);
    });

    testWidgets('should say when only dialogs closed', (tester) async {
      // Arrange & Act
      await checkOnScreen(tester, const [], closedPageCount: 0);

      // Assert
      expect(find.textContaining('Only dialogs'), findsOneWidget);
      expect(find.textContaining('No page was closed yet'), findsNothing);
    });
  });
}

class _FakeClosedPages extends DebugClosedPages {
  _FakeClosedPages(this.result, this.closedPageCount);

  final List<DebugRetainedPage>? result;

  @override
  final int closedPageCount;

  @override
  bool get hasClosed => true;

  @override
  Future<List<DebugRetainedPage>?> check() async => result;
}
