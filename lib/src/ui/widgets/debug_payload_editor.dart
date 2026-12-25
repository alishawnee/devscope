import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// An editable JSON body in a [DebugSectionCard] (the resend screen's).
class DebugPayloadEditor extends StatelessWidget {
  const DebugPayloadEditor({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return DebugSectionCard(
      title: 'Payload (editable JSON)',
      icon: Icons.edit_note_outlined,
      iconColor: DkColors.accent,
      child: DkTextField(
        controller: controller,
        placeholder: '{\n  "key": "value"\n}',
        maxLines: 12,
        minLines: 6,
        textStyle: DkTypography.code.copyWith(color: DkColors.white),
        fillColor: DkColors.gray950,
        textInputAction: TextInputAction.newline,
        keyboardType: TextInputType.multiline,
      ),
    );
  }
}
