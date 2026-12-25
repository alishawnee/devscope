import 'package:devscope/src/network/chaos/debug_endpoint_rule.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// One endpoint rule of the debug network chaos, with a remove button.
class DebugEndpointRuleTile extends StatelessWidget {
  const DebugEndpointRuleTile({
    super.key,
    required this.rule,
    required this.onRemove,
  });

  final DebugEndpointRule rule;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DkText(rule.pathDescription, style: DkTextStyle.bodyMedium),
              DkText(rule.summary, style: DkTextStyle.caption),
            ],
          ),
        ),
        DkIconButton.sm(
          icon: Icons.delete_outline,
          tooltip: 'Remove rule',
          iconColor: DkColors.white,
          onPressed: onRemove,
        ),
      ],
    );
  }
}
