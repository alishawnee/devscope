import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/models/debug_endpoint_timing.dart';
import 'package:devscope/src/network/screens/debug_network_call_screen.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The endpoints of the captured calls, the slowest first, to copy for the
/// backend team. A tap opens the slowest call of one.
class DebugSlowEndpointsScreen extends StatefulWidget {
  const DebugSlowEndpointsScreen({super.key, this.networkLog, this.chaos});

  /// [DebugNetworkLog.instance] when null.
  final DebugNetworkLog? networkLog;

  /// [DebugNetworkChaos.instance] when null.
  final DebugNetworkChaos? chaos;

  /// An average wait a user notices, and one a user gives up on.
  static const Duration slowWait = Duration(seconds: 1);
  static const Duration verySlowWait = Duration(seconds: 3);

  @override
  State<DebugSlowEndpointsScreen> createState() =>
      _DebugSlowEndpointsScreenState();
}

class _DebugSlowEndpointsScreenState extends State<DebugSlowEndpointsScreen>
    with DebugDarkModeWhileOpen {
  DebugEndpointOrder order = DebugEndpointOrder.average;

  void openSlowestCall(DebugEndpointTiming timing) {
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) => DebugNetworkCallScreen(
          callId: timing.slowestCall.id,
          networkLog: widget.networkLog,
          chaos: widget.chaos,
        ),
      ),
    );
  }

  Future<void> copy(List<DebugEndpointTiming> timings) async {
    await Clipboard.setData(
      ClipboardData(
        text: [
          'Slowest endpoints, by ${order.label.toLowerCase()}:',
          for (final timing in timings)
            '${timing.name} (${timing.host}): ${timing.summary}',
        ].join('\n'),
      ),
    );
    if (!mounted) return;
    DkToast.showSuccess(context, 'Endpoints copied');
  }

  static DkTextColor colorOf(Duration wait) =>
      wait >= DebugSlowEndpointsScreen.verySlowWait
      ? DkTextColor.error
      : wait >= DebugSlowEndpointsScreen.slowWait
      ? DkTextColor.warning
      : DkTextColor.tertiary;

  @override
  Widget build(BuildContext context) {
    final networkLog = widget.networkLog ?? DebugNetworkLog.instance;
    return ListenableBuilder(
      listenable: networkLog,
      builder: (context, _) {
        final timings = debugEndpointTimings(networkLog.calls, order: order);
        final hasManyHosts =
            {for (final timing in timings) timing.host}.length > 1;
        return DkPanelPage(
          title: const DkText('Slowest endpoints', style: DkTextStyle.titleLg),
          actions: [
            DkIconButton.sm(
              icon: Icons.copy_all_rounded,
              tooltip: 'Copy the endpoints',
              iconColor: DkColors.white,
              onPressed: timings.isEmpty ? null : () => copy(timings),
            ),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: DkSpacing.space4.allInsets,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DebugChoiceChips<DebugEndpointOrder>(
                      choices: DebugEndpointOrder.values,
                      selectedChoice: order,
                      labelOf: (order) => order.label,
                      onSelected: (order) => setState(() => this.order = order),
                    ),
                    DkSpacing.verticalSpaceSm,
                    DkText(
                      'Of the last ${networkLog.capacity} calls, as the phone '
                      'waited: the server and the connection. Mocks, network '
                      'chaos and cancelled calls are left out.',
                      style: DkTextStyle.caption,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: timings.isEmpty
                    ? const Center(
                        child: DkText(
                          'No answered call yet. Use the app, then look here.',
                          color: DkTextColor.tertiary,
                          textAlign: TextAlign.center,
                          style: DkTextStyle.body,
                        ),
                      )
                    : ListView.separated(
                        itemCount: timings.length,
                        separatorBuilder: (context, index) => const Divider(
                          height: DkBorderWidth.regular,
                          color: DkColors.gray800,
                        ),
                        itemBuilder: (context, index) => _DebugEndpointTile(
                          timing: timings[index],
                          order: order,
                          showsHost: hasManyHosts,
                          onTap: () => openSlowestCall(timings[index]),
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

class _DebugEndpointTile extends StatelessWidget {
  const _DebugEndpointTile({
    required this.timing,
    required this.order,
    required this.showsHost,
    required this.onTap,
  });

  final DebugEndpointTiming timing;
  final DebugEndpointOrder order;
  final bool showsHost;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: DkSpacing.space4,
          vertical: DkSpacing.space3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DkText(
              timing.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: DkTextStyle.bodyMedium,
            ),
            if (showsHost)
              DkText(
                timing.host,
                color: DkTextColor.tertiary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DkTextStyle.caption,
              ),
            DkText(
              [
                timing.summary,
                if (order == DebugEndpointOrder.total)
                  'total ${debugWaitLabel(timing.total)}',
              ].join(' · '),
              color: _DebugSlowEndpointsScreenState.colorOf(
                order == DebugEndpointOrder.longest
                    ? timing.longest
                    : timing.average,
              ),
              style: DkTextStyle.caption,
            ),
          ],
        ),
      ),
    );
  }
}
