import 'package:devscope/src/mock/app/dev_mocks.dart';
import 'package:devscope/src/mock/app/widgets/debug_mock_endpoint_tile.dart';
import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_issue.dart';
import 'package:devscope/src/mock/core/dev_mock_result.dart';
import 'package:devscope/src/mock/core/dev_mock_set.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The Mocks tool: the master switch, the scenario, a forced response per
/// endpoint, the mock state, what was wrong in the mocks, and the last
/// requests they saw. Everything shown is masked.
class DebugMocksScreen extends StatefulWidget {
  const DebugMocksScreen({super.key, this.mocks});

  /// [DevMocks.instance] when null.
  final DevMocks? mocks;

  /// How many of the last requests are listed.
  static const int recentRequestCount = 20;

  @override
  State<DebugMocksScreen> createState() => _DebugMocksScreenState();
}

class _DebugMocksScreenState extends State<DebugMocksScreen>
    with DebugDarkModeWhileOpen {
  DevMocks get mocks => widget.mocks ?? DevMocks.instance;

  String _query = '';

  /// How many endpoints are built at first and by each "Show more": a set
  /// can hold hundreds, and the list is rebuilt on every request.
  static const int _endpointPageSize = 50;
  int _shownEndpointCount = _endpointPageSize;

  static String _mask(String text) =>
      SensitiveDataRedactor.standard.redactText(text);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: mocks,
      builder: (context, _) {
        final set = mocks.mockSet;
        return DkPanelPage(
          title: const DkText('Mocks', style: DkTextStyle.titleLg),
          actions: [
            DkIconButton.sm(
              icon: Icons.refresh,
              tooltip: 'Read the mocks again',
              iconColor: DkColors.white,
              onPressed: mocks.isConfigured ? mocks.reload : null,
            ),
            DkIconButton.sm(
              icon: Icons.restart_alt,
              tooltip: 'Reset state and forced responses',
              iconColor: DkColors.white,
              onPressed: set == null ? null : _resetAll,
            ),
          ],
          body: ListView(
            padding: DkSpacing.space4.allInsets,
            children: [
              _switchCard(set),
              if (set != null) ...[
                DkSpacing.verticalSpaceMd,
                _scenarioCard(set),
                DkSpacing.verticalSpaceMd,
                _endpointsCard(set),
                DkSpacing.verticalSpaceMd,
                _stateCard(),
                if (mocks.issues.isNotEmpty) ...[
                  DkSpacing.verticalSpaceMd,
                  _issuesCard(mocks.issues),
                ],
                DkSpacing.verticalSpaceMd,
                _recentCard(mocks.recentEvents),
              ],
            ],
          ),
        );
      },
    );
  }

  void _resetAll() {
    mocks
      ..clearForcedResponses()
      ..resetState();
    DkToast.showSuccess(context, 'State and forced responses reset');
  }

  Widget _switchCard(DevMockSet? set) {
    final status = switch (mocks.loadState) {
      DevMocksLoadState.idle => 'Not configured',
      DevMocksLoadState.loading => 'Reading the mocks…',
      DevMocksLoadState.failed =>
        'Could not read the mocks: ${mocks.loadError ?? 'unknown error'}',
      DevMocksLoadState.ready =>
        '${_mask(set?.manifest.name ?? 'Mocks')} · '
            '${set?.endpoints.length ?? 0} endpoints',
    };
    return DebugSectionCard(
      title: 'Serve mocks',
      icon: Icons.dns_outlined,
      iconColor: DkColors.toolViolet,
      trailing: Switch(
        value: mocks.isEnabled,
        onChanged: mocks.isConfigured ? mocks.setEnabled : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DkText(
            status,
            color: mocks.loadState == DevMocksLoadState.failed
                ? DkTextColor.error
                : DkTextColor.secondary,
            style: DkTextStyle.caption,
          ),
          if (mocks.source case final source?)
            DkText(
              _mask(source.description),
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          DkText(
            mocks.isEnabled
                ? 'Requests a mock matches never leave the device; '
                      'the others follow the unmatched policy.'
                : 'Off: every request goes to the real API.',
            color: DkTextColor.tertiary,
            style: DkTextStyle.caption,
          ),
        ],
      ),
    );
  }

  Widget _scenarioCard(DevMockSet set) {
    final active = mocks.activeScenario;
    final names = {
      for (final scenario in set.scenarios) scenario.id: scenario.name,
    };
    return DebugSectionCard(
      title: 'Scenario',
      icon: Icons.theater_comedy_outlined,
      iconColor: DkColors.toolAmber,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (set.scenarios.isEmpty)
            const DkText(
              'None in scenarios/.',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            )
          else
            DebugChoiceChips<String?>(
              choices: [null, ...names.keys],
              selectedChoice: active?.id,
              labelOf: (id) => id == null ? 'None' : _mask(names[id]!),
              onSelected: mocks.activateScenario,
            ),
          if (active?.description case final description?) ...[
            DkSpacing.verticalSpaceSm,
            DkText(
              _mask(description),
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          ],
        ],
      ),
    );
  }

  Widget _endpointsCard(DevMockSet set) {
    final query = _query.trim().toLowerCase();
    final endpoints = [
      for (final endpoint in set.endpoints)
        if (query.isEmpty || _matches(endpoint, query)) endpoint,
    ];
    return DebugSectionCard(
      title: 'Endpoints',
      icon: Icons.alt_route,
      iconColor: DkColors.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DkTextField(
            placeholder: 'Search by path or id',
            prefixIcon: Icons.search,
            onChanged: (text) => setState(() {
              _query = text;
              _shownEndpointCount = _endpointPageSize;
            }),
          ),
          DkSpacing.verticalSpaceSm,
          if (endpoints.isEmpty)
            const DkText(
              'No endpoint.',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          for (final endpoint in endpoints.take(_shownEndpointCount))
            DebugMockEndpointTile(
              endpoint: endpoint,
              forcedResponse: mocks.forcedResponseFor(endpoint.id),
              defaultStatus: set.manifest.defaults.status,
              onForce: (name) => mocks.forceResponse(endpoint.id, name),
            ),
          if (endpoints.length > _shownEndpointCount)
            DkButton.secondary(
              text:
                  'Show more (${endpoints.length - _shownEndpointCount} left)',
              size: DkButtonSize.small,
              isFullWidth: true,
              onPressed: () =>
                  setState(() => _shownEndpointCount += _endpointPageSize),
            ),
        ],
      ),
    );
  }

  static bool _matches(DevMockEndpoint endpoint, String query) {
    final route = endpoint.request;
    return [
      endpoint.id,
      route.path ?? '',
      route.pathPattern ?? '',
      ...route.methods,
    ].any((text) => text.toLowerCase().contains(query));
  }

  Widget _stateCard() {
    final state = mocks.state;
    final masked = SensitiveDataRedactor.standard.redactValue(state);
    return DebugSectionCard(
      title: 'State',
      icon: Icons.memory,
      iconColor: DkColors.toolTeal,
      trailing: DkIconButton.sm(
        icon: Icons.restart_alt,
        tooltip: 'Reset the state',
        iconColor: DkColors.white,
        onPressed: state.isEmpty ? null : mocks.resetState,
      ),
      child: DebugKeyValueBlock(
        entries: {
          if (masked case final Map<Object?, Object?> values)
            for (final MapEntry(:key, :value) in values.entries)
              '$key': '$value',
        },
      ),
    );
  }

  Widget _issuesCard(List<DevMockIssue> issues) {
    return DebugSectionCard(
      title: 'Issues (${issues.length})',
      icon: Icons.rule,
      iconColor: DkColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final issue in issues)
            Padding(
              padding: DkSpacing.space1.verticalInsets,
              child: DkText(
                _mask('$issue'),
                color: switch (issue.severity) {
                  DevMockIssueSeverity.error => DkTextColor.error,
                  DevMockIssueSeverity.warning => DkTextColor.warning,
                  _ => DkTextColor.secondary,
                },
                style: DkTextStyle.caption,
              ),
            ),
        ],
      ),
    );
  }

  Widget _recentCard(List<DevMockEvent> events) {
    final recent = events.reversed
        .take(DebugMocksScreen.recentRequestCount)
        .toList();
    return DebugSectionCard(
      title: 'Recent requests',
      icon: Icons.history,
      iconColor: DkColors.toolSky,
      child: recent.isEmpty
          ? const DkText(
              'None yet.',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final event in recent) _eventRow(event)],
            ),
    );
  }

  Widget _eventRow(DevMockEvent event) {
    final request = event.request;
    final path = const DebugHttpRedactor().redactUrl(Uri(path: request.path));
    final result = event.result;
    final outcome = result == null
        ? 'passed through'
        : result.isUnmatched
        ? 'unmatched (${result.status})'
        : '${_mask(result.label)} · '
              '${result.fault?.name ?? result.status}';
    final time = event.time.toLocal().toIso8601String().substring(11, 19);
    return Padding(
      padding: DkSpacing.space1.verticalInsets,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DkText(
            '${request.method} $path',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: DkTextStyle.bodyMedium,
          ),
          DkText(
            '$time · $outcome',
            color: event.isMatched
                ? DkTextColor.secondary
                : DkTextColor.tertiary,
            style: DkTextStyle.caption,
          ),
        ],
      ),
    );
  }
}
