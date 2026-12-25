import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/export/debug_network_har_sharer.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/screens/debug_network_call_screen.dart';
import 'package:devscope/src/network/screens/debug_network_chaos_screen.dart';
import 'package:devscope/src/network/screens/debug_slow_endpoints_screen.dart';
import 'package:devscope/src/network/widgets/debug_network_call_tile.dart';
import 'package:devscope/src/network/widgets/debug_network_chaos_banner.dart';
import 'package:devscope/src/shared/debug_share_origin.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The debug network inspector: every captured call, newest first, with a
/// search over URL, method, status and request id, and a filter by outcome.
class DebugNetworkInspectorScreen extends StatefulWidget {
  const DebugNetworkInspectorScreen({super.key, this.networkLog, this.chaos});

  /// [DebugNetworkLog.instance] when null.
  final DebugNetworkLog? networkLog;

  /// [DebugNetworkChaos.instance] when null.
  final DebugNetworkChaos? chaos;

  @override
  State<DebugNetworkInspectorScreen> createState() =>
      _DebugNetworkInspectorScreenState();
}

class _DebugNetworkInspectorScreenState
    extends State<DebugNetworkInspectorScreen>
    with DebugDarkModeWhileOpen {
  /// null shows every outcome.
  static const List<DebugNetworkCallOutcome?> _outcomeFilters = [
    null,
    ...DebugNetworkCallOutcome.values,
  ];

  String searchQuery = '';
  DebugNetworkCallOutcome? selectedOutcome;
  final GlobalKey shareButtonKey = GlobalKey();

  /// Shares [calls] as HAR, the share sheet anchored to the share button.
  Future<void> shareAsHar(List<DebugNetworkCall> calls) {
    final origin = debugShareOriginOf(shareButtonKey.currentContext);
    return shareDebugNetworkHarFrom(
      context,
      calls,
      sharePositionOrigin: origin,
    );
  }

  void openCall(DebugNetworkCall call) {
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) => DebugNetworkCallScreen(
          callId: call.id,
          networkLog: widget.networkLog,
          chaos: widget.chaos,
        ),
      ),
    );
  }

  void openChaos() {
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) => DebugNetworkChaosScreen(chaos: widget.chaos),
      ),
    );
  }

  void openSlowEndpoints() {
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) => DebugSlowEndpointsScreen(
          networkLog: widget.networkLog,
          chaos: widget.chaos,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final networkLog = widget.networkLog ?? DebugNetworkLog.instance;
    final chaos = widget.chaos ?? DebugNetworkChaos.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([networkLog, chaos]),
      builder: (context, _) {
        final calls = networkLog.calls;
        final shownCalls = [
          for (final call in calls)
            if (call.matchesSearch(searchQuery) &&
                (selectedOutcome == null || call.outcome == selectedOutcome))
              call,
        ];
        return DkPanelPage(
          title: DkText(
            'Network (${calls.length})',
            style: DkTextStyle.titleLg,
          ),
          actions: [
            DkIconButton.sm(
              icon: Icons.hourglass_bottom,
              tooltip: 'Slowest endpoints',
              iconColor: DkColors.white,
              onPressed: openSlowEndpoints,
            ),
            DkIconButton.sm(
              icon: Icons.bolt,
              tooltip: 'Network chaos',
              iconColor: DkColors.white,
              onPressed: openChaos,
            ),
            DkIconButton.sm(
              key: shareButtonKey,
              icon: Icons.ios_share_outlined,
              tooltip: 'Export as HAR',
              iconColor: DkColors.white,
              onPressed: shownCalls.isEmpty
                  ? null
                  : () => shareAsHar(shownCalls),
            ),
            DkIconButton.sm(
              icon: Icons.delete_sweep_outlined,
              tooltip: 'Clear calls',
              iconColor: DkColors.white,
              onPressed: calls.isEmpty ? null : networkLog.clear,
            ),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (chaos.settings.isActive)
                DebugNetworkChaosBanner(onTap: openChaos),
              Padding(
                padding: DkSpacing.space4.allInsets,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DkTextField(
                      placeholder: 'Search URL, method, status or request id',
                      prefixIcon: Icons.search,
                      onChanged: (query) => setState(() => searchQuery = query),
                    ),
                    DkSpacing.verticalSpaceSm,
                    DebugChoiceChips<DebugNetworkCallOutcome?>(
                      choices: _outcomeFilters,
                      selectedChoice: selectedOutcome,
                      labelOf: (outcome) => outcome?.label ?? 'All',
                      onSelected: (outcome) =>
                          setState(() => selectedOutcome = outcome),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: shownCalls.isEmpty
                    ? Center(
                        child: DkText(
                          calls.isEmpty
                              ? 'No calls yet. Use the app and they appear here.'
                              : 'No call matches the search or filter.',
                          color: DkTextColor.tertiary,
                          textAlign: TextAlign.center,
                          style: DkTextStyle.body,
                        ),
                      )
                    : ListView.separated(
                        itemCount: shownCalls.length,
                        separatorBuilder: (context, index) => const Divider(
                          height: DkBorderWidth.regular,
                          color: DkColors.gray800,
                        ),
                        itemBuilder: (context, index) => DebugNetworkCallTile(
                          call: shownCalls[index],
                          onTap: () => openCall(shownCalls[index]),
                        ),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
