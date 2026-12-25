import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/kit/debug_module_registry.dart';
import 'package:devscope/src/modules/built_in_debug_modules.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(
    'DebugModuleRegistry keeps the modules in order and runs their lifecycle',
    () {
      test('should keep the modules in the order they were given', () {
        // Arrange
        final firstModule = _RecordingDebugModule('first');
        final secondModule = _RecordingDebugModule('second');

        // Act
        final registry = DebugModuleRegistry([firstModule, secondModule]);

        // Assert
        expect(registry.modules, [firstModule, secondModule]);
      });

      test('should initialise every module when it is created', () {
        // Arrange
        final module = _RecordingDebugModule('module');

        // Act
        DebugModuleRegistry([module]);

        // Assert
        expect(module.initCount, 1);
      });

      test('should dispose every module when it is disposed', () {
        // Arrange
        final module = _RecordingDebugModule('module');
        final registry = DebugModuleRegistry([module]);

        // Act
        registry.dispose();

        // Assert
        expect(module.disposeCount, 1);
      });

      test('should refuse two modules with the same id', () {
        // Arrange
        final modules = [
          _RecordingDebugModule('same'),
          _RecordingDebugModule('same'),
        ];

        // Act
        DebugModuleRegistry createRegistry() => DebugModuleRegistry(modules);

        // Assert
        expect(createRegistry, throwsArgumentError);
      });

      test('should find a module by its id', () {
        // Arrange
        final module = _RecordingDebugModule('network');
        final registry = DebugModuleRegistry([module]);

        // Act
        final foundModule = registry.moduleById('network');

        // Assert
        expect(foundModule, module);
      });

      test('should return null for an id no module has', () {
        // Arrange
        final registry = DebugModuleRegistry([
          _RecordingDebugModule('network'),
        ]);

        // Act
        final foundModule = registry.moduleById('storage');

        // Assert
        expect(foundModule, isNull);
      });

      test('should not let the module list be changed', () {
        // Arrange
        final registry = DebugModuleRegistry([
          _RecordingDebugModule('network'),
        ]);

        // Act
        void addModule() =>
            registry.modules.add(_RecordingDebugModule('extra'));

        // Assert
        expect(addModule, throwsUnsupportedError);
      });
    },
  );

  group('builtInDebugModules lists the shipped tools', () {
    test('should list every tool with unique ids in tile order', () {
      // Arrange

      // Act
      final modules = builtInDebugModules();

      // Assert
      expect(modules.map((module) => module.title), [
        'Logs',
        'Network inspector',
        'Errors',
        'Crashes',
        'Timeline',
        'State',
        'Storage',
        'Current user',
        'Performance',
        'Device',
        'App info',
        'Report a bug',
        'Environment',
        'Network chaos',
        'Mocks',
        'Clock',
        'App version',
        'Feature flags',
        'UI and accessibility',
        'Start fresh',
        'Navigation',
        'Deep links',
      ]);
      expect(modules.map((module) => module.id).toSet(), hasLength(22));
    });

    test('should put the simulation tools in Test and simulate', () {
      // Arrange

      // Act
      final simulationTitles = [
        for (final module in builtInDebugModules())
          if (module.group == DebugModuleGroup.simulate) module.title,
      ];

      // Assert
      expect(simulationTitles, [
        'Report a bug',
        'Environment',
        'Network chaos',
        'Mocks',
        'Clock',
        'App version',
        'Feature flags',
        'UI and accessibility',
        'Start fresh',
      ]);
    });
  });
}

class _RecordingDebugModule extends DebugModule {
  _RecordingDebugModule(this.id);

  @override
  final String id;

  int initCount = 0;
  int disposeCount = 0;

  @override
  String get title => id;

  @override
  IconData get icon => Icons.extension_outlined;

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  @override
  void init() => initCount++;

  @override
  void dispose() => disposeCount++;
}
