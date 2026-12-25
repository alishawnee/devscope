import 'package:devscope/src/mock/core/dev_mock_endpoint.dart';
import 'package:devscope/src/mock/core/dev_mock_response.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// One mock endpoint: its route, id and the response forced on it, if
/// any. A tap picks the response ([onForce]).
class DebugMockEndpointTile extends StatelessWidget {
  const DebugMockEndpointTile({
    super.key,
    required this.endpoint,
    required this.forcedResponse,
    required this.defaultStatus,
    required this.onForce,
  });

  final DevMockEndpoint endpoint;

  /// The response forced now (by the tester or the scenario), or null.
  final String? forcedResponse;

  /// The status of a response that sets none (dev_mocks.yaml's defaults).
  final int defaultStatus;

  /// Forces the response named, or none for null.
  final ValueChanged<String?> onForce;

  static String routeOf(DevMockEndpoint endpoint) {
    final route = endpoint.request;
    final methods = route.methods.join('|');
    return _mask('$methods ${route.path ?? route.pathPattern ?? ''}');
  }

  static String responseLabel(DevMockResponse response, int defaultStatus) {
    final outcome =
        response.fault?.name ?? '${response.status ?? defaultStatus}';
    return '${_mask(response.name)} ($outcome)';
  }

  static String _mask(String text) =>
      SensitiveDataRedactor.standard.redactText(text);

  Future<void> _pick(BuildContext context) async {
    final picked = await DkBottomSheet.show<_Pick>(
      context: context,
      isScrollControlled: true,
      child: _DebugMockResponseSheet(
        endpoint: endpoint,
        forcedResponse: forcedResponse,
        defaultStatus: defaultStatus,
      ),
    );
    if (picked != null) onForce(picked.responseName);
  }

  @override
  Widget build(BuildContext context) {
    final forced = forcedResponse;
    return InkWell(
      onTap: () => _pick(context),
      child: Padding(
        padding: DkSpacing.space2.verticalInsets,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DkText(
                    routeOf(endpoint),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.bodyMedium,
                  ),
                  DkText(
                    forced == null
                        ? '${_mask(endpoint.id)} · automatic'
                        : '${_mask(endpoint.id)} · forced: ${_mask(forced)}',
                    color: forced == null
                        ? DkTextColor.tertiary
                        : DkTextColor.warning,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: DkColors.gray400),
          ],
        ),
      ),
    );
  }
}

/// The sheet's answer: a response name, or null for automatic.
class _Pick {
  const _Pick(this.responseName);

  final String? responseName;
}

class _DebugMockResponseSheet extends StatelessWidget {
  const _DebugMockResponseSheet({
    required this.endpoint,
    required this.forcedResponse,
    required this.defaultStatus,
  });

  final DevMockEndpoint endpoint;
  final String? forcedResponse;
  final int defaultStatus;

  @override
  Widget build(BuildContext context) {
    final responses = {
      for (final response in endpoint.responses) response.name: response,
    };
    return SingleChildScrollView(
      padding: DkSpacing.bottomSheetPadding,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DkBottomSheetDragHandle(),
          DkText(
            DebugMockEndpointTile.routeOf(endpoint),
            style: DkTextStyle.titleSm,
          ),
          if (endpoint.description case final description?)
            DkText(
              SensitiveDataRedactor.standard.redactText(description),
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          DkSpacing.verticalSpaceMd,
          const DkText('Answer with', style: DkTextStyle.label),
          DkSpacing.verticalSpaceSm,
          DebugChoiceChips<String?>(
            choices: [null, ...responses.keys],
            selectedChoice: forcedResponse,
            labelOf: (name) => name == null
                ? 'Automatic (when rules)'
                : DebugMockEndpointTile.responseLabel(
                    responses[name]!,
                    defaultStatus,
                  ),
            onSelected: (name) => Navigator.of(context).pop(_Pick(name)),
          ),
        ],
      ),
    );
  }
}
