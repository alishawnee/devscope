import 'package:devscope/devscope.dart';
import 'package:devscope/src/deep_links/debug_deep_links_module.dart';
import 'package:devscope/src/panel/debug_panel_attacher.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<DebugTestNotification> handled;

  setUp(() {
    handled = [];
    DevScope.configure(
      DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        opensOnShake: false,
        onTestNotification: handled.add,
        testNotifications: const {
          'Shipped': DebugTestNotification(
            title: 'Order shipped',
            body: 'On its way',
            data: {'action_url': 'myapp://orders/5'},
            isTapped: true,
          ),
        },
      ),
    );
  });
  tearDown(() {
    DebugPanelAttacher.removeBugButton();
    DevScope.reset();
  });

  /// The app with the panel open on the page that writes a notification.
  Future<void> pumpPage(WidgetTester tester) async {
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
    await tester.tap(find.text('Send a test notification'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  test('should show the tool to an app that opens no links', () {
    expect(const DebugDeepLinksModule().isAvailable, isTrue);
  });

  testWidgets('should close the panel and hand over what was typed', (
    tester,
  ) async {
    // Arrange
    await pumpPage(tester);
    await tester.enterText(field('Title'), 'Hello');
    await tester.enterText(field('Data (JSON)'), '{"route": "/orders/5"}');

    // Act
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    // Assert
    expect(find.byType(DebugHomeScreen), findsNothing);
    expect(find.text('app screen'), findsOneWidget);
    final notification = handled.single;
    expect(notification.title, 'Hello');
    expect(notification.body, isNull);
    expect(notification.data, {'route': '/orders/5'});
    expect(notification.isTapped, isFalse);
    expect(notification.id, isNotEmpty);
  });

  testWidgets('should send a saved notification as it is', (tester) async {
    // Arrange
    await pumpPage(tester);

    // Act
    await tester.tap(find.text('Shipped'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    // Assert
    final notification = handled.single;
    expect(notification.title, 'Order shipped');
    expect(notification.body, 'On its way');
    expect(notification.data, {'action_url': 'myapp://orders/5'});
    expect(notification.isTapped, isTrue);
  });

  testWidgets('should have the last one sent when opened again', (
    tester,
  ) async {
    // Arrange
    await pumpPage(tester);
    await tester.enterText(field('Title'), 'Hello');
    await tester.enterText(field('Data (JSON)'), '{"pin": "4821"}');
    await tester.tap(find.text('Tapped'));
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    // Act
    await tester.tap(find.byIcon(Icons.bug_report_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deep links'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send a test notification'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    // Assert
    expect(handled, hasLength(2));
    expect(handled.last.title, 'Hello');
    expect(handled.last.data, {'pin': '4821'});
    expect(handled.last.isTapped, isTrue);
    expect(handled.last.id, isNot(handled.first.id));
  });

  testWidgets('should let the keyboard correct the texts, not the data', (
    tester,
  ) async {
    // Arrange

    // Act
    await pumpPage(tester);

    // Assert
    final title = tester.widget<TextField>(field('Title'));
    final data = tester.widget<TextField>(field('Data (JSON)'));
    expect(title.autocorrect, isTrue);
    expect(data.autocorrect, isFalse);
    expect(data.smartQuotesType, SmartQuotesType.disabled);
    expect(data.smartDashesType, SmartDashesType.disabled);
  });

  testWidgets('should say what is wrong and send nothing', (tester) async {
    // Arrange
    await pumpPage(tester);

    // Act
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    final isEmptyRefused = find
        .text('Enter a title, a body or data')
        .evaluate()
        .isNotEmpty;
    await tester.enterText(field('Data (JSON)'), 'orders');
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();

    // Assert
    expect(isEmptyRefused, isTrue);
    expect(find.textContaining('Enter a JSON object'), findsOneWidget);
    expect(handled, isEmpty);
    expect(DebugNotificationLog.instance.newestFirst, isEmpty);
  });
}
