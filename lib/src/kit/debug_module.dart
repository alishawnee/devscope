import 'package:flutter/widgets.dart';

/// The section of the debug home a module's tile sits in.
///
/// New values may come in a minor release: give a `switch` over it a
/// default case.
enum DebugModuleGroup {
  /// Read what the app is doing: logs, calls, errors, session, storage.
  inspect,

  /// Change or fake something to test it: chaos, environment, look.
  simulate,

  /// Jump to screens and samples.
  screens;

  String get title => switch (this) {
    inspect => 'Inspect',
    simulate => 'Test and simulate',
    screens => 'Screens',
  };
}

/// One tool of the debug panel, shown as a tile on the debug home.
///
/// A new tool implements this and is added to the registry
/// (the kit's built-in modules, or `DevScopeConfig.extraModules`),
/// without editing the home screen. Tapping its tile pushes [build] as a
/// page.
///
/// A module keeps what it collects in memory only, bounded, and masks it
/// with `SensitiveDataRedactor` before showing or exporting it.
abstract class DebugModule {
  const DebugModule();

  /// Stable and unique among the registered modules.
  String get id;

  /// The tile's label.
  String get title;

  IconData get icon;

  /// The home section of the tile.
  DebugModuleGroup get group => DebugModuleGroup.inspect;

  /// The tile's icon color; its group's color (blue, amber, teal) when
  /// null.
  Color? get accentColor => null;

  /// A short live status on the tile (a count, "On"), or null for none.
  String? get statusLabel => null;

  /// Notifies when [statusLabel] may have changed, so the tile updates while
  /// the home is open; null when it is read only as the home builds.
  Listenable? get statusListenable => null;

  /// The module's page.
  Widget build(BuildContext context);

  /// Whether the module is shown. A tool that needs something from the
  /// app (a route stack, feature flags) hides itself when the app gave
  /// nothing for it.
  bool get isAvailable => true;

  /// Called once when the registry is created: start listening here.
  void init() {}

  /// Called once when the registry is disposed: release what [init] took.
  void dispose() {}
}
