import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos_settings.dart';
import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/network/chaos/debug_network_preset.dart';
import 'package:devscope/src/network/widgets/debug_endpoint_rule_sheet.dart';
import 'package:devscope/src/network/widgets/debug_endpoint_rule_tile.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Network chaos: try a slow, unstable or missing network in one tap, delay
/// every request, fail every request (offline, timeout, 401, 500) or some
/// of them, or fail or mock single endpoints. Held in memory, so
/// a restart turns it all off.
class DebugNetworkChaosScreen extends StatefulWidget {
  const DebugNetworkChaosScreen({super.key, this.chaos});

  /// [DebugNetworkChaos.instance] when null.
  final DebugNetworkChaos? chaos;

  @override
  State<DebugNetworkChaosScreen> createState() =>
      _DebugNetworkChaosScreenState();
}

class _DebugNetworkChaosScreenState extends State<DebugNetworkChaosScreen>
    with DebugDarkModeWhileOpen {
  Future<void> addRule() async {
    final draft = await DkBottomSheet.show<DebugEndpointRuleDraft>(
      context: context,
      isScrollControlled: true,
      child: const DebugEndpointRuleSheet(),
    );
    if (draft == null || !mounted) return;
    final chaos = widget.chaos ?? DebugNetworkChaos.instance;
    if (draft.fault == DebugNetworkFault.mockResponse) {
      chaos.addMockRule(
        path: draft.pathContains,
        statusCode: draft.mockStatusCode,
        body: draft.mockBody,
      );
    } else {
      chaos.addRule(path: draft.pathContains, fault: draft.fault);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chaos = widget.chaos ?? DebugNetworkChaos.instance;

    return ListenableBuilder(
      listenable: chaos,
      builder: (context, _) {
        final settings = chaos.settings;
        return DkPanelPage(
          title: const DkText('Network chaos', style: DkTextStyle.titleLg),
          actions: [
            DkIconButton.sm(
              icon: Icons.restart_alt,
              tooltip: 'Turn everything off',
              iconColor: DkColors.white,
              onPressed: settings.isActive ? chaos.reset : null,
            ),
          ],
          body: ListView(
            padding: DkSpacing.space4.allInsets,
            children: [
              if (settings.isSessionExpiryArmed) ...[
                const DkText(
                  'Session expiry armed: the next signed-in request gets '
                  'a 401, once. Turn everything off to cancel it.',
                  color: DkTextColor.warning,
                  style: DkTextStyle.bodyMedium,
                ),
                DkSpacing.verticalSpaceMd,
              ],
              DebugSectionCard(
                title: 'Network',
                icon: Icons.network_check,
                iconColor: DkColors.info,
                child: DebugChoiceChips<DebugNetworkPreset?>(
                  choices: DebugNetworkPreset.values,
                  selectedChoice: settings.preset,
                  labelOf: (preset) => preset!.label,
                  onSelected: (preset) => chaos.applyPreset(preset!),
                ),
              ),
              DkSpacing.verticalSpaceMd,
              DebugSectionCard(
                title: 'Delay every request',
                icon: Icons.hourglass_bottom,
                iconColor: DkColors.warning,
                child: DebugChoiceChips<Duration>(
                  choices: DebugNetworkChaosSettings.latencyChoices,
                  selectedChoice: settings.latency,
                  labelOf: _latencyLabel,
                  onSelected: chaos.setLatency,
                ),
              ),
              DkSpacing.verticalSpaceMd,
              DebugSectionCard(
                title: 'Fail every request',
                icon: Icons.cloud_off_outlined,
                iconColor: DkColors.error,
                child: DebugChoiceChips<DebugNetworkFault>(
                  choices: DebugNetworkFault.globalFaults,
                  selectedChoice: settings.globalFault,
                  labelOf: (fault) => fault.label,
                  onSelected: chaos.setGlobalFault,
                ),
              ),
              DkSpacing.verticalSpaceMd,
              DebugSectionCard(
                title: 'Lose some requests',
                icon: Icons.signal_wifi_bad,
                iconColor: DkColors.error,
                child: DebugChoiceChips<double>(
                  choices: DebugNetworkChaosSettings.dropRateChoices,
                  selectedChoice: settings.dropRate,
                  labelOf: (rate) => '${(rate * 100).round()}%',
                  onSelected: chaos.setDropRate,
                ),
              ),
              DkSpacing.verticalSpaceMd,
              DebugSectionCard(
                title: 'Endpoint rules',
                icon: Icons.alt_route,
                iconColor: DkColors.info,
                trailing: DkIconButton.sm(
                  icon: Icons.add,
                  tooltip: 'Add an endpoint rule',
                  iconColor: DkColors.white,
                  onPressed: addRule,
                ),
                child: settings.rules.isEmpty
                    ? const DkText(
                        'None. A rule wins over the faults above.',
                        style: DkTextStyle.caption,
                      )
                    : Column(
                        children: [
                          for (final rule in settings.rules)
                            DebugEndpointRuleTile(
                              rule: rule,
                              onRemove: () => chaos.removeRule(rule.id),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  static String _latencyLabel(Duration latency) {
    if (latency == Duration.zero) return 'None';
    if (latency.inMilliseconds < 1000) return '${latency.inMilliseconds} ms';
    return '${latency.inSeconds} s';
  }
}
