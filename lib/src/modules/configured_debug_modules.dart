import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/kit/debug_module_registry.dart';
import 'package:devscope/src/modules/built_in_debug_modules.dart';

/// The built-in modules (less `DevScopeConfig.hiddenModuleIds`), then
/// the app's own (`DevScopeConfig.extraModules`), less every module, the
/// app's included, that is not [DebugModule.isAvailable] (or throws when
/// asked). An app module
/// with a built-in's id takes that built-in's place.
List<DebugModule> configuredDebugModules() {
  final config = DebugKitRuntime.config;
  final builtIns = builtInDebugModules();
  assert(() {
    final builtInIds = {for (final module in builtIns) module.id};
    final unknownIds = config.hiddenModuleIds.difference(builtInIds);
    if (unknownIds.isEmpty) return true;
    throw ArgumentError.value(
      unknownIds,
      'hiddenModuleIds',
      'names no built-in tool; the built-in ids are: '
          '${builtInIds.join(', ')}',
    );
  }());
  final appModulesById = <String, DebugModule>{
    for (final module in config.extraModules) module.id: module,
  };
  return [
        for (final module in builtIns)
          if (!config.hiddenModuleIds.contains(module.id))
            appModulesById.remove(module.id) ?? module,
        ...appModulesById.values,
      ]
      .where(
        (module) => debugReadModule(
          module,
          'isAvailable',
          read: () => module.isAvailable,
          fallback: false,
        ),
      )
      .toList();
}

/// The panel's tools, built from the configuration on first use and built
/// again after the next `DevScope.configure`.
abstract final class DebugPanelModules {
  static DebugModuleRegistry? _registry;

  static DebugModuleRegistry get registry =>
      _registry ??= DebugModuleRegistry(configuredDebugModules());

  /// Drops the registry, so the next read builds it from the configuration
  /// in use then.
  static void rebuildOnNextRead() {
    _registry?.dispose();
    _registry = null;
  }
}
