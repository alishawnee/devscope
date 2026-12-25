import 'package:devscope/src/network/chaos/debug_network_fault.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// What [DebugEndpointRuleSheet] pops with.
typedef DebugEndpointRuleDraft = ({
  String pathContains,
  DebugNetworkFault fault,
  int mockStatusCode,
  String mockBody,
});

/// The form for a new endpoint rule: the path to match, the fault, and for
/// a mock response its status and body. Pops with a
/// [DebugEndpointRuleDraft], or null on dismiss.
class DebugEndpointRuleSheet extends StatefulWidget {
  const DebugEndpointRuleSheet({super.key});

  static const List<DebugNetworkFault> ruleFaults = [
    DebugNetworkFault.mockResponse,
    DebugNetworkFault.offline,
    DebugNetworkFault.timeout,
    DebugNetworkFault.unauthorized,
    DebugNetworkFault.serverError,
  ];

  @override
  State<DebugEndpointRuleSheet> createState() => _DebugEndpointRuleSheetState();
}

class _DebugEndpointRuleSheetState extends State<DebugEndpointRuleSheet> {
  final TextEditingController pathController = TextEditingController();
  final TextEditingController statusController = TextEditingController(
    text: '200',
  );
  final TextEditingController bodyController = TextEditingController();
  DebugNetworkFault selectedFault = DebugNetworkFault.mockResponse;
  String? pathError;
  String? statusError;

  @override
  void dispose() {
    pathController.dispose();
    statusController.dispose();
    bodyController.dispose();
    super.dispose();
  }

  void addRule() {
    final pathContains = pathController.text.trim();
    final mockStatusCode = int.tryParse(statusController.text.trim());
    final isMock = selectedFault == DebugNetworkFault.mockResponse;
    final isStatusValid =
        !isMock ||
        (mockStatusCode != null &&
            mockStatusCode >= 100 &&
            mockStatusCode < 600);
    setState(() {
      pathError = pathContains.isEmpty ? 'Enter part of the path' : null;
      statusError = isStatusValid ? null : 'Enter a status from 100 to 599';
    });
    if (pathError != null || statusError != null) return;
    Navigator.of(context).pop<DebugEndpointRuleDraft>((
      pathContains: pathContains,
      fault: selectedFault,
      mockStatusCode: mockStatusCode ?? 200,
      mockBody: bodyController.text,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isMock = selectedFault == DebugNetworkFault.mockResponse;
    return SafeArea(
      child: Padding(
        padding: DkSpacing.bottomSheetPadding,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const DkBottomSheetDragHandle(),
              DkSpacing.verticalSpaceMd,
              const DkText('Add an endpoint rule', style: DkTextStyle.titleLg),
              DkSpacing.verticalSpaceMd,
              DkTextField(
                controller: pathController,
                label: 'Path contains',
                placeholder: '/v1/profile',
                errorText: pathError,
              ),
              DkSpacing.verticalSpaceMd,
              DebugChoiceChips<DebugNetworkFault>(
                choices: DebugEndpointRuleSheet.ruleFaults,
                selectedChoice: selectedFault,
                labelOf: (fault) => fault.label,
                onSelected: (fault) => setState(() => selectedFault = fault),
              ),
              if (isMock) ...[
                DkSpacing.verticalSpaceMd,
                DkTextField(
                  controller: statusController,
                  label: 'Status',
                  keyboardType: TextInputType.number,
                  errorText: statusError,
                ),
                DkSpacing.verticalSpaceMd,
                DkTextField(
                  controller: bodyController,
                  label: 'Body (JSON or text)',
                  placeholder: '{"message": "mocked"}',
                  maxLines: 6,
                  minLines: 3,
                ),
              ],
              DkSpacing.verticalSpaceLg,
              DkButton.primary(
                text: 'Add rule',
                isFullWidth: true,
                onPressed: addRule,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
