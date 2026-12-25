import 'dart:async';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/deep_links/debug_deep_link_log.dart';
import 'package:devscope/src/deep_links/debug_deep_links_module.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Talker talker;
  late List<Uri> openedLinks;
  late String location;

  setUp(() {
    talker = Talker(settings: TalkerSettings(useConsoleLogs: false));
    openedLinks = [];
    location = '/home';
  });
  tearDown(() {
    DebugPanelAttacher.removeBugButton();
    DevScope.reset();
  });

  void configure({bool isFailing = false}) => DevScope.configure(
    DevScopeConfig(
      talker: talker,
      opensOnShake: false,
      currentRouteLocation: () => location,
      deepLinks: const {'Order': 'myapp://orders/5'},
      openDeepLink: (link) {
        if (isFailing) throw StateError('no such screen');
        openedLinks.add(link);
        location = '/orders/5';
      },
    ),
  );

  /// The app with the panel open on the Deep links tool.
  Future<void> pumpTool(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(800, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Scaffold(body: Text('app screen')),
      ),
    );
    DevScope.attach(navigatorKey);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bug_report_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deep links'));
    await tester.pumpAndSettle();
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(DebugDeepLinkLog.settleTime);
    await tester.pumpAndSettle();
  }

  test('should show the tool only when the app can open a link', () {
    // Arrange
    const module = DebugDeepLinksModule();
    final isAvailableBefore = module.isAvailable;

    // Act
    configure();

    // Assert
    expect(isAvailableBefore, isFalse);
    expect(module.isAvailable, isTrue);
  });

  testWidgets('should close the panel, open the link and say where it landed', (
    tester,
  ) async {
    // Arrange
    configure();
    await pumpTool(tester);
    await tester.enterText(find.byType(TextField), 'myapp://orders/5');

    // Act
    await tester.tap(find.text('Open'));
    await settle(tester);

    // Assert
    expect(openedLinks, [Uri.parse('myapp://orders/5')]);
    expect(find.byType(DebugHomeScreen), findsNothing);
    expect(find.text('app screen'), findsOneWidget);
    expect(
      DebugDeepLinkLog.instance.newestFirst.single.outcome,
      'Landed on /orders/5',
    );
  });

  testWidgets('should put a saved link in the field', (tester) async {
    // Arrange
    configure();
    await pumpTool(tester);

    // Act
    await tester.tap(find.text('Order'));
    await tester.pumpAndSettle();

    // Assert
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'myapp://orders/5');
  });

  testWidgets('should refuse a text that is no link', (tester) async {
    // Arrange
    configure();
    await pumpTool(tester);
    await tester.enterText(find.byType(TextField), 'orders');

    // Act
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Assert
    expect(openedLinks, isEmpty);
    expect(find.textContaining('Enter a link'), findsOneWidget);
  });

  testWidgets('should log and keep why the app could not open a link', (
    tester,
  ) async {
    // Arrange
    configure(isFailing: true);
    await pumpTool(tester);
    await tester.enterText(find.byType(TextField), 'myapp://nowhere');

    // Act
    await tester.tap(find.text('Open'));
    await settle(tester);

    // Assert
    expect(tester.takeException(), isNull);
    final opened = DebugDeepLinkLog.instance.newestFirst.single;
    expect(opened.outcome, contains('no such screen'));
    expect(
      talker.history.map((entry) => entry.message),
      contains(contains('could not open myapp://nowhere')),
    );
  });

  group('the link log says where a link landed', () {
    void use(FutureOr<void> Function(Uri link) openDeepLink) =>
        DevScope.configure(
          DevScopeConfig(
            talker: talker,
            opensOnShake: false,
            currentRouteLocation: () => location,
            openDeepLink: openDeepLink,
          ),
        );

    testWidgets('should not wait for a pushed screen to be closed', (
      tester,
    ) async {
      // Arrange
      final screenClosed = Completer<void>();
      use((link) {
        location = '/orders/5';
        return screenClosed.future;
      });

      // Act
      final opening = DebugDeepLinkLog.instance.open(Uri.parse('/orders/5'));
      await tester.pump(DebugDeepLinkLog.settleTime);
      await opening;

      // Assert
      expect(
        DebugDeepLinkLog.instance.newestFirst.single.outcome,
        'Landed on /orders/5',
      );
    });

    testWidgets('should say so when the app did not move', (tester) async {
      // Arrange
      use((link) {});

      // Act
      final opening = DebugDeepLinkLog.instance.open(Uri.parse('/nowhere'));
      await tester.pump(DebugDeepLinkLog.settleTime);
      await opening;

      // Assert
      expect(
        DebugDeepLinkLog.instance.newestFirst.single.outcome,
        'Stayed on /home',
      );
    });
  });

  testWidgets('should copy a notification with its time and masked link', (
    tester,
  ) async {
    // Arrange
    configure();
    var copiedText = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = '${(call.arguments as Map<Object?, Object?>)['text']}';
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpTool(tester);
    DebugNotificationLog.instance.record(
      title: 'Order shipped',
      link: Uri.parse('myapp://orders/5?token=abc123'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order shipped'));
    await tester.pumpAndSettle();

    // Act
    await tester.tap(find.byTooltip('Copy the notification'));
    await tester.pumpAndSettle();

    // Assert
    expect(copiedText, contains('"receivedAt"'));
    expect(copiedText, contains('myapp://orders/5'));
    expect(copiedText, isNot(contains('abc123')));
  });

  testWidgets('should show a notification and open its link', (tester) async {
    // Arrange
    configure();
    await pumpTool(tester);
    DebugNotificationLog.instance.record(
      title: 'Order shipped',
      body: 'On its way',
      data: {'link': 'myapp://orders/5', 'pin': '4821'},
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order shipped'));
    await tester.pumpAndSettle();
    final isPinShown = find
        .textContaining('4821', findRichText: true)
        .evaluate()
        .isNotEmpty;

    // Act
    await tester.tap(find.text('Open its link'));
    await settle(tester);

    // Assert
    expect(isPinShown, isFalse);
    expect(openedLinks, [Uri.parse('myapp://orders/5')]);
    expect(find.text('app screen'), findsOneWidget);
  });
}
