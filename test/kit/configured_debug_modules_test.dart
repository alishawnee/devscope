import 'package:devscope/devscope.dart';
import 'package:devscope/src/modules/configured_debug_modules.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(DevScope.reset);

  group('the panel tools combine the built-in and the app ones', () {
    test('should put an app tool with a built-in id in its place', () {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          extraModules: const [_AppModule(id: 'logs', title: 'App logs')],
        ),
      );

      // Act
      final modules = configuredDebugModules();

      // Assert
      final logsModules = modules.where((module) => module.id == 'logs');
      expect(logsModules.single.title, 'App logs');
      expect(modules.first.id, 'logs');
    });

    test('should add the other app tools after the built-in ones', () {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          extraModules: const [_AppModule(id: 'session', title: 'Session')],
        ),
      );

      // Act
      final modules = configuredDebugModules();

      // Assert
      expect(modules.last.id, 'session');
    });

    test('should refuse two app tools that share an id', () {
      // Arrange

      // Act
      DevScopeConfig configureTwoSessionTools() => DevScopeConfig(
        talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
        extraModules: const [
          _AppModule(id: 'session', title: 'Session'),
          _AppModule(id: 'session', title: 'Another session'),
        ],
      );

      // Assert
      expect(configureTwoSessionTools, throwsAssertionError);
    });

    test('should refuse a hidden id that names no built-in tool', () {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          hiddenModuleIds: const {'networks'},
        ),
      );

      // Act
      void buildModules() => configuredDebugModules();

      // Assert
      expect(buildModules, throwsArgumentError);
    });

    test('should leave out an app tool that is not available', () {
      // Arrange
      DevScope.configure(
        DevScopeConfig(
          talker: Talker(settings: TalkerSettings(useConsoleLogs: false)),
          extraModules: const [
            _AppModule(id: 'session', title: 'Session', isAvailable: false),
          ],
        ),
      );

      // Act
      final modules = configuredDebugModules();

      // Assert
      expect(modules.map((module) => module.id), isNot(contains('session')));
    });
  });

  group('the global network fault applies to every request', () {
    test('should refuse a mock response for every request', () {
      // Arrange
      final chaos = DebugNetworkChaos();

      // Act
      void mockEveryRequest() =>
          chaos.setGlobalFault(DebugNetworkFault.mockResponse);

      // Assert
      expect(mockEveryRequest, throwsArgumentError);
      expect(chaos.settings.globalFault, DebugNetworkFault.none);
    });
  });
}

class _AppModule extends DebugModule {
  const _AppModule({
    required this.id,
    required this.title,
    this.isAvailable = true,
  });

  @override
  final bool isAvailable;

  @override
  final String id;

  @override
  final String title;

  @override
  IconData get icon => Icons.extension_outlined;

  @override
  Widget build(BuildContext context) => Text(title);
}
