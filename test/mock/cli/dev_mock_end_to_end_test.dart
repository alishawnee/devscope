import 'dart:io';

import 'package:devscope/devscope.dart';
import 'package:devscope/src/mock/cli/dev_mock_cli_context.dart';
import 'package:devscope/src/mock/cli/server/dev_mock_server.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dev_mock_cli_test_helpers.dart';

// The example mocks through every step a team takes: import recorded calls,
// validate, export, serve, and read the same files in the app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final example = '${Directory.current.path}/example/mocks';
  final har = '${Directory.current.path}/$cliFixtures/har/fake_shop.har';

  late Directory app;
  late Directory folder;

  setUp(() async {
    app = tempFolder('end_to_end');
    folder = Directory('${app.path}/mocks');
    copyFolder(example, folder.path);
    final imported = await runMock(['import', 'har', har], root: app);
    expect(imported.code, 0, reason: '${imported.out}\n${imported.err}');
  });
  tearDown(() => app.deleteSync(recursive: true));

  group('recorded calls imported into the example mocks', () {
    test('should still validate', () async {
      // Arrange

      // Act
      final run = await runMock(['validate'], root: app);

      // Assert
      expect(run.code, 0, reason: '${run.out}\n${run.err}');
      expect(
        File('${folder.path}/endpoints/v1/orders/id/get.yaml').existsSync(),
        isTrue,
      );
    });

    test('should export to WireMock and to Dart', () async {
      // Arrange
      final wiremock = '${app.path}/wiremock';
      final dart = '${app.path}/lib/dev_mocks.g.dart';
      final wiremockArguments = ['export', 'wiremock', '--out', wiremock];
      final dartArguments = ['export', 'dart', '--out', dart];

      // Act
      final toWireMock = await runMock(wiremockArguments, root: app);
      final toDart = await runMock(dartArguments, root: app);

      // Assert
      expect(toWireMock.code, 0, reason: toWireMock.err);
      expect(toDart.code, 0, reason: toDart.err);
      final mapping = File('$wiremock/mappings/v1.orders.id.get.json');
      expect(mapping.existsSync(), isTrue);
      final generated = File(dart).readAsStringSync();
      expect(generated, contains("'endpoints/v1/orders/id/get.yaml':"));
      expect(generated, contains("'endpoints/products/list.yaml':"));
    });

    test('should answer an imported call from mock serve', () async {
      // Arrange
      final server = DevMockServer(DevMockFolder(folder), watch: false);
      final base = await server.start();
      addTearDown(server.close);

      // Act
      final order = await httpCall('GET', base.resolve('/v1/orders/1001'));

      // Assert
      expect(order.status, 200, reason: order.body);
      expect(jsonObject(order.body), contains('status'));
    });

    test('should answer an imported call in the app too', () async {
      // Arrange
      final mocks = DevMocks.forTest();
      addTearDown(mocks.reset);
      final source = DevMockSource.map(filesIn(folder));
      final request = DevMockRequest(method: 'GET', path: '/v1/orders/1001');

      // Act
      await mocks.configure(
        DevMockConfig(source: source, enabledByDefault: true),
      );
      final result = mocks.handle(request);

      // Assert
      expect(mocks.loadState, DevMocksLoadState.ready, reason: mocks.loadError);
      expect(result?.label, 'v1.orders.id.get/ok');
    });
  });
}
