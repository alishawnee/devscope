import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/config/devscope_config.dart';
import 'package:devscope/src/home/widgets/debug_build_header.dart';
import 'package:devscope/src/home/widgets/debug_tool_grid_section.dart';
import 'package:devscope/src/home/widgets/debug_tool_tile.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/modules/configured_debug_modules.dart';
import 'package:devscope/src/qa/debug_qa_gate.dart';
import 'package:devscope/src/qa/debug_qa_screens.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The debug panel's home, opened by the bug button: square tiles for the
/// app's quick actions (`DevScopeConfig.quickActions`), then every
/// registered module, grouped as Inspect, Test and simulate, and Screens.
/// A tile shows its module's live status (a count, "On").
class DebugHomeScreen extends StatefulWidget {
  const DebugHomeScreen({super.key, this.modules});

  /// The tools shown; `DevScope.moduleRegistry`'s when null.
  final List<DebugModule>? modules;

  /// The route name the bug button opens the home with.
  static const String routeName = DebugPanelState.homeRouteName;

  /// Pushes the home on [navigator], unless the kit is off or a home is
  /// open or being opened ([DebugPanelState.isOpen], which turns true at
  /// once so a second tap in the same frame pushes nothing).
  static void open(NavigatorState navigator) {
    if (!DebugKit.isEnabled || DebugPanelState.isOpen.value) return;
    DebugPanelState.markOpening();
    final pushed = navigator.push(
      debugKitRoute<void>(
        name: routeName,
        builder: (context) => const DebugHomeScreen(),
      ),
    );
    // A push that never builds (the navigator went away) must not leave
    // the panel marked open.
    pushed.whenComplete(DebugPanelState.markOpeningEnded);
  }

  @override
  State<DebugHomeScreen> createState() => _DebugHomeScreenState();
}

class _DebugHomeScreenState extends State<DebugHomeScreen>
    with DebugDarkModeWhileOpen {
  /// The quick actions running now, by [_actionKey].
  final Set<(String, IconData, int)> runningActions = {};

  /// The app builds its actions anew each time, so one is known by what it
  /// shows, and by its turn among others that show the same.
  static (String, IconData, int) _actionKey(
    List<DebugKitQuickAction> actions,
    int index,
  ) {
    final action = actions[index];
    final before = actions
        .take(index)
        .where(
          (other) => other.label == action.label && other.icon == action.icon,
        );
    return (action.label, action.icon, before.length);
  }

  @override
  void initState() {
    super.initState();
    DebugPanelState.markHomeMounted();
  }

  @override
  void dispose() {
    DebugPanelState.markHomeUnmounted();
    super.dispose();
  }

  void openModule(DebugModule module) {
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: module.build,
        name: DebugPanelState.moduleRouteName(module.id),
      ),
    );
  }

  Future<void> runQuickAction(
    DebugKitQuickAction action,
    (String, IconData, int) key,
  ) async {
    if (runningActions.contains(key)) return;
    setState(() => runningActions.add(key));
    try {
      await action.onTap(context);
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.error(
        'Debug quick action failed: ${action.label}',
        error,
        stackTrace,
      );
      if (mounted) DkToast.showError(context, '${action.label} failed');
    } finally {
      if (mounted) setState(() => runningActions.remove(key));
    }
  }

  /// The Quick actions section for [actions].
  Widget quickActionsSection(List<DebugKitQuickAction> actions) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsetsDirectional.only(top: DkSpacing.space4),
      child: DebugToolGridSection(
        title: 'Quick actions',
        tiles: [
          for (final (index, action) in actions.indexed)
            DebugToolTile(
              icon: action.icon,
              label: action.label,
              accentColor: action.accentColor ?? DkColors.success,
              statusLabel: action.statusLabel,
              isBusy:
                  action.isBusy ||
                  runningActions.contains(_actionKey(actions, index)),
              onTap: action.isEnabled
                  ? () => runQuickAction(action, _actionKey(actions, index))
                  : null,
            ),
        ],
      ),
    );
  }

  /// The app's quick actions, or a note when its builder threw: the tools
  /// below (Logs above all) must stay within reach.
  Widget appQuickActions(
    BuildContext context,
    DevScopeConfig config,
    DebugKitQuickActionsBuilder quickActions,
  ) {
    try {
      return quickActions(context, quickActionsSection);
    } catch (error, stackTrace) {
      debugReportFailedCallback(config, 'quickActions', error, stackTrace);
      return Padding(
        padding: EdgeInsetsDirectional.only(top: DkSpacing.space4),
        child: const DkText(
          'The app could not give its quick actions (see Logs).',
          color: DkTextColor.warning,
          style: DkTextStyle.caption,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // An app route to the panel shows nothing in a release build.
    if (!DebugKit.isEnabled) return const SizedBox.shrink();
    // Pushed by the app itself, past the opener: the same QA rules and
    // access gate apply.
    final blockedReason = DebugQaGate.homeBlockedReason();
    if (blockedReason != null) {
      return DebugQaRefusalScreen(reason: blockedReason);
    }
    final config = DebugKitRuntime.config;
    final modules = widget.modules ?? DebugPanelModules.registry.modules;
    final quickActions = config.quickActions;
    final statusListenables = [
      for (final module in modules)
        ?debugReadModule(
          module,
          'statusListenable',
          read: () => module.statusListenable,
          fallback: null,
        ),
    ];

    return DkPanelPage(
      title: DkText(config.homeTitle, style: DkTextStyle.titleLg),
      body: ListenableBuilder(
        listenable: Listenable.merge(statusListenables),
        builder: (context, _) => ListView(
          padding: DkSpacing.space4.allInsets,
          children: [
            const DebugQaBuildBanner(),
            const DebugBuildHeader(),
            if (quickActions != null)
              appQuickActions(context, config, quickActions),
            for (final group in DebugModuleGroup.values)
              if (modules.any((module) => module.group == group)) ...[
                DkSpacing.verticalSpaceLg,
                DebugToolGridSection(
                  title: group.title,
                  tiles: [
                    for (final module in modules)
                      if (module.group == group)
                        DebugToolTile(
                          icon: module.icon,
                          label: module.title,
                          statusLabel: debugReadModule(
                            module,
                            'statusLabel',
                            read: () => module.statusLabel,
                            fallback: null,
                          ),
                          accentColor: module.accentColor ?? group.accentColor,
                          onTap: () => openModule(module),
                        ),
                  ],
                ),
              ],
          ],
        ),
      ),
    );
  }
}
