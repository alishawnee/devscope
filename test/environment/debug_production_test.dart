import 'package:devscope/devscope.dart';
import 'package:devscope/src/environment/debug_production.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final config = DevScopeConfig(
    environments: const [
      DebugKitEnvironmentInfo(name: 'dev', baseUrl: 'https://dev.example.com'),
      DebugKitEnvironmentInfo(
        name: 'live',
        baseUrl: 'https://api.example.com/',
        isProduction: true,
      ),
      DebugKitEnvironmentInfo(
        name: 'shared test',
        baseUrl: 'https://one.example.com/test',
      ),
      DebugKitEnvironmentInfo(
        name: 'shared port',
        baseUrl: 'https://one.example.com:9000',
      ),
      DebugKitEnvironmentInfo(
        name: 'shared live',
        baseUrl: 'https://one.example.com/live',
        isProduction: true,
      ),
    ],
    switchEnvironment: (_) {},
    qaAccess: DevScopeQaAccess.callback(
      (context) async => true,
      productionHosts: const {'pay.example.com'},
    ),
  );

  group('debugIsProductionUrl', () {
    for (final (url, isProduction) in [
      ('https://api.example.com/v1/cards?x=1', true),
      ('https://API.example.com/v1/cards', true),
      ('http://api.example.com/v1/cards', true),
      ('https://api.example.com:8443/v1', true),
      ('https://one.example.com:9000/test/v1', false),
      ('https://eu.pay.example.com/v1', true),
      ('https://one.example.com/live/v1', true),
      ('https://one.example.com/other', true),
      ('https://one.example.com/test/v1', false),
      ('https://dev.example.com/v1/cards', false),
      ('https://elsewhere.example.org/live', false),
      ('/v1/cards', false),
      ('', false),
    ]) {
      test('should be $isProduction for "$url"', () {
        // Arrange

        // Act
        final result = debugIsProductionUrl(url, config);

        // Assert
        expect(result, isProduction);
      });
    }
  });
}
