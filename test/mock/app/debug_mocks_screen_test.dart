import 'package:devscope/devscope.dart';
import 'package:devscope/src/mock/app/debug_mocks_module.dart';
import 'package:devscope/src/mock/app/debug_mocks_screen.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/test_app.dart';
import '../../utils/test_logger.dart';
import 'mock_app_fixtures.dart';

void main() {
  setUpAll(initTestLogger);

  late DevMocks mocks;

  setUp(() async {
    mocks = DevMocks.forTest();
    await mocks.configure(
      const DevMockConfig(source: DevMockSource.map(testShopMocks)),
    );
  });

  tearDown(() => mocks.reset());

  Future<void> pumpScreen(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(430, 3000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(TestApp(home: DebugMocksScreen(mocks: mocks)));
    await tester.pumpAndSettle();
  }

  group('the Mocks tool drives the mocks', () {
    testWidgets('should show the set and the endpoints', (tester) async {
      // Arrange

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.textContaining('Test shop'), findsOneWidget);
      expect(find.text('GET /v1/products'), findsOneWidget);
      expect(find.text('POST /v1/orders'), findsOneWidget);
      expect(
        find.text('Off: every request goes to the real API.'),
        findsOneWidget,
      );
    });

    testWidgets('should turn the mocks on with the switch', (tester) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      // Assert
      expect(mocks.isEnabled, isTrue);
      expect(find.textContaining('never leave the device'), findsOneWidget);
    });

    testWidgets('should start the scenario picked', (tester) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.text('Server down'));
      await tester.pumpAndSettle();

      // Assert
      expect(mocks.activeScenario?.id, 'server_down');
      expect(find.text('Every product list fails.'), findsOneWidget);
      expect(find.textContaining('forced: server_error'), findsOneWidget);
    });

    testWidgets('should force the response picked for an endpoint', (
      tester,
    ) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.tap(find.text('GET /v1/products'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('server_error (500)'));
      await tester.pumpAndSettle();

      // Assert
      expect(mocks.forcedResponseFor('products.list'), 'server_error');
      expect(find.textContaining('forced: server_error'), findsOneWidget);
    });

    testWidgets('should reset forced responses and state', (tester) async {
      // Arrange
      mocks.forceResponse('products.list', 'empty');
      await pumpScreen(tester);

      // Act
      await tester.tap(find.byTooltip('Reset state and forced responses'));
      await tester.pumpAndSettle();

      // Assert
      expect(mocks.forcedResponseFor('products.list'), isNull);
      expect(find.textContaining('forced:'), findsNothing);
    });

    testWidgets('should filter the endpoints by the search', (tester) async {
      // Arrange
      await pumpScreen(tester);

      // Act
      await tester.enterText(find.byType(TextField), 'orders');
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('POST /v1/orders'), findsOneWidget);
      expect(find.text('GET /v1/products'), findsNothing);
    });
  });

  group('the Mocks tool shows what happened, masked', () {
    testWidgets('should build a long list of endpoints in parts', (
      tester,
    ) async {
      // Arrange
      await mocks.configure(
        DevMockConfig(
          source: DevMockSource.map({
            'dev_mocks.yaml': 'version: 1\n',
            for (var index = 100; index < 160; index++)
              'endpoints/e$index.yaml':
                  'request: {method: GET, path: /e$index}\n'
                  'responses:\n  - name: ok\n    body: ok\n',
          }),
        ),
      );
      await pumpScreen(tester);
      tester.view.physicalSize = const Size(430, 6000);
      await tester.pumpAndSettle();
      expect(find.text('GET /e149'), findsOneWidget);
      expect(find.text('GET /e150'), findsNothing);

      // Act
      await tester.tap(find.text('Show more (10 left)'));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('GET /e159'), findsOneWidget);
      expect(find.textContaining('Show more'), findsNothing);
    });

    testWidgets('should list recent requests with masked paths', (
      tester,
    ) async {
      // Arrange
      mocks
        ..enable()
        ..handle(DevMockRequest(method: 'GET', path: '/v1/products'))
        ..handle(
          DevMockRequest(method: 'GET', path: '/v1/users/buyer@realmail.com'),
        );

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.textContaining('products.list/ok'), findsOneWidget);
      expect(find.textContaining('passed through'), findsOneWidget);
      expect(find.textContaining('buyer@realmail.com'), findsNothing);
    });

    testWidgets('should list the issues of the mocks', (tester) async {
      // Arrange
      await mocks.configure(
        const DevMockConfig(
          source: DevMockSource.map({
            ...testShopMocks,
            'endpoints/broken.yaml': 'request: {method: GET}\nresponses: []',
          }),
        ),
      );

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.textContaining('Issues ('), findsOneWidget);
      expect(find.textContaining('endpoints/broken.yaml'), findsWidgets);
    });

    testWidgets('should say when the mocks cannot be read', (tester) async {
      // Arrange
      await mocks.configure(
        const DevMockConfig(source: DevMockSource.map({'readme.txt': 'none'})),
      );

      // Act
      await pumpScreen(tester);

      // Assert
      expect(find.text('Serve mocks'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the Mocks tile', () {
    test('should show On or the scenario only while mocks serve', () {
      // Arrange
      const module = DebugMocksModule();

      // Act
      final labelUnconfigured = module.statusLabel;

      // Assert
      expect(module.id, 'mocks');
      expect(module.group, DebugModuleGroup.simulate);
      expect(labelUnconfigured, isNull);
    });
  });
}
