import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/storage/debug_storage.dart';
import 'package:devscope/src/storage/debug_storage_entry.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_code_block.dart';
import 'package:devscope/src/ui/widgets/debug_confirm_sheet.dart';
import 'package:devscope/src/ui/widgets/debug_json_tree.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One entry of a storage: its masked value, and what the storage allows
/// (change it, delete it). Pops with what was done, or null.
class DebugStorageEntryScreen extends StatefulWidget {
  const DebugStorageEntryScreen({
    super.key,
    required this.storage,
    required this.entry,
    this.onChanged,
  });

  final DebugStorage storage;
  final DebugStorageEntry entry;

  /// Called once the app saved or deleted the entry, even when the tester
  /// left the page meanwhile.
  final VoidCallback? onChanged;

  @override
  State<DebugStorageEntryScreen> createState() =>
      _DebugStorageEntryScreenState();
}

class _DebugStorageEntryScreenState extends State<DebugStorageEntryScreen>
    with DebugDarkModeWhileOpen {
  late final TextEditingController valueController = TextEditingController(
    text: entry.editableText,
  );
  String? valueError;
  bool isBusy = false;

  DebugStorageEntry get entry => widget.entry;

  bool get canEdit => widget.storage.write != null && entry.isEditable;

  @override
  void dispose() {
    valueController.dispose();
    super.dispose();
  }

  Future<void> copyValue() async {
    await Clipboard.setData(ClipboardData(text: entry.shownText));
    if (!mounted) return;
    DkToast.showSuccess(context, 'Value copied (masked)');
  }

  Future<void> save() async {
    final write = widget.storage.write;
    if (write == null) return;
    final Object value;
    try {
      value = entry.parse(valueController.text);
    } on FormatException catch (problem) {
      setState(() => valueError = problem.message);
      return;
    }
    setState(() => valueError = null);
    await change(
      () => write(entry.key, value),
      done: '${entry.shownKey} saved',
      failure: '${entry.shownKey} could not be saved',
    );
  }

  Future<void> delete() async {
    final remove = widget.storage.remove;
    if (remove == null) return;
    final isConfirmed = await DkBottomSheet.show<bool>(
      context: context,
      isScrollControlled: true,
      child: DebugConfirmSheet(
        title: 'Delete ${entry.shownKey}?',
        message:
            'It is deleted from ${widget.storage.name} on this device. This '
            'cannot be undone.',
        confirmLabel: 'Delete',
      ),
    );
    if (isConfirmed != true || !mounted) return;
    await change(
      () => remove(entry.key),
      done: '${entry.shownKey} deleted',
      failure: '${entry.shownKey} could not be deleted',
    );
  }

  /// Runs the app's [action], then closes the page with [done]. When it
  /// throws, the page stays open and shows [failure].
  Future<void> change(
    FutureOr<void> Function() action, {
    required String done,
    required String failure,
  }) async {
    final onChanged = widget.onChanged;
    setState(() => isBusy = true);
    try {
      await action();
      onChanged?.call();
      // Not when the tester went back meanwhile: it would close the page
      // below too.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop(done);
      }
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.error(
        'Debug storage: $failure in ${widget.storage.name}',
        SensitiveDataRedactor.standard.redactText('$error'),
        stackTrace,
      );
      if (mounted) DkToast.showError(context, '$failure (see Logs)');
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: DkText(
        entry.shownKey,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DkTextStyle.titleLg,
      ),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugSectionCard(
            title: 'Value (${entry.typeLabel})',
            icon: Icons.data_object,
            iconColor: DkColors.info,
            trailing: DkIconButton.sm(
              icon: Icons.copy,
              tooltip: 'Copy the value',
              iconColor: DkColors.white,
              onPressed: copyValue,
            ),
            child: switch (DebugJsonTree.tryDecode(entry.shownValue)) {
              final Object json => DebugJsonTree(data: json),
              null => DebugCodeBlock(content: entry.shownText),
            },
          ),
          if (canEdit) ...[DkSpacing.verticalSpaceMd, _editor()],
          if (widget.storage.write != null && !entry.isEditable) ...[
            DkSpacing.verticalSpaceMd,
            const DkText(
              'A value of this type cannot be changed here.',
              color: DkTextColor.tertiary,
              style: DkTextStyle.caption,
            ),
          ],
          if (widget.storage.remove != null) ...[
            DkSpacing.verticalSpaceLg,
            DkButton.danger(
              text: 'Delete',
              isFullWidth: true,
              onPressed: isBusy ? null : delete,
            ),
          ],
        ],
      ),
    );
  }

  Widget _editor() {
    final isBool = entry.value is bool;
    return DebugSectionCard(
      title: 'New value',
      icon: Icons.edit_outlined,
      iconColor: DkColors.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (entry.isPartlyShown) ...[
            const DkText(
              'The value is masked: enter the whole new one.',
              color: DkTextColor.warning,
              style: DkTextStyle.caption,
            ),
            DkSpacing.verticalSpaceSm,
          ],
          if (isBool)
            DebugChoiceChips<String>(
              choices: const ['true', 'false'],
              selectedChoice: valueController.text,
              labelOf: (choice) => choice,
              onSelected: (choice) =>
                  setState(() => valueController.text = choice),
            )
          else
            DkTextField(
              controller: valueController,
              label: 'Value',
              errorText: valueError,
              maxLines: entry.value is num ? 1 : 8,
              minLines: 1,
              keyboardType: entry.value is num
                  ? const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    )
                  : TextInputType.multiline,
            ),
          if (isBool && valueError != null)
            DkText(
              valueError!,
              color: DkTextColor.error,
              style: DkTextStyle.caption,
            ),
          DkSpacing.verticalSpaceMd,
          DkButton.primary(
            text: 'Save',
            isFullWidth: true,
            isLoading: isBusy,
            onPressed: isBusy ? null : save,
          ),
        ],
      ),
    );
  }
}
