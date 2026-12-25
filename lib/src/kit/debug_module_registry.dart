import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:meta/meta.dart' show internal;

/// The debug panel's modules, in menu order (`DevScope.moduleRegistry`):
/// read [modules] or find one with [moduleById].
///
/// The kit builds and disposes it: creating the registry calls
/// [DebugModule.init] on each module, and [dispose] calls
/// [DebugModule.dispose]; one that throws is logged. Two modules may not share
/// an id.
final class DebugModuleRegistry {
  @internal
  DebugModuleRegistry(List<DebugModule> modules)
    : modules = List.unmodifiable(modules) {
    final moduleIds = <String>{};
    for (final module in this.modules) {
      if (!moduleIds.add(module.id)) {
        throw ArgumentError.value(
          module.id,
          'modules',
          'Two debug modules share the id',
        );
      }
    }
    for (final module in this.modules) {
      debugReadModule<void>(module, 'init', read: module.init, fallback: null);
    }
  }

  /// The tools, in menu order.
  final List<DebugModule> modules;

  /// The tool with [moduleId], or null.
  DebugModule? moduleById(String moduleId) {
    for (final module in modules) {
      if (module.id == moduleId) return module;
    }
    return null;
  }

  /// Disposes every module; the kit's own, never the app's to call.
  @internal
  void dispose() {
    for (final module in modules) {
      debugReadModule<void>(
        module,
        'dispose',
        read: module.dispose,
        fallback: null,
      );
    }
  }
}
