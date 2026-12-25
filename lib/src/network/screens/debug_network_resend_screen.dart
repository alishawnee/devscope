import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/environment/debug_production.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/replay/debug_network_resender.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_confirm_sheet.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_payload_editor.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Sends a captured call again, its URL and body editable first. Masked
/// values must be filled in by hand (Send stays off while any is left); prod
/// and QA builds (`DebugKit.isQaBuild`) refuse the resend, and anything but
/// a GET asks for a confirmation (it may move money again).
class DebugNetworkResendScreen extends StatefulWidget {
  const DebugNetworkResendScreen({
    super.key,
    required this.call,
    this.isProduction,
  });

  final DebugNetworkCall call;

  /// Whether the app talks to production; read from the kit's environment
  /// when null.
  final bool? isProduction;

  @override
  State<DebugNetworkResendScreen> createState() =>
      _DebugNetworkResendScreenState();
}

class _DebugNetworkResendScreenState extends State<DebugNetworkResendScreen>
    with DebugDarkModeWhileOpen {
  late final TextEditingController urlController = TextEditingController(
    text: DebugNetworkResender.editableUrlOf(widget.call),
  );
  late final TextEditingController bodyController = TextEditingController(
    text: DebugNetworkResender.editableBodyOf(widget.call),
  );
  bool isSending = false;

  bool get isProd =>
      widget.isProduction ??
      // Not known: treated as production, where nothing is sent again.
      (debugReadEnvironment(DebugKitRuntime.config)?.isProduction ?? true);

  /// Whether the URL is production's, though the app uses another server
  /// now: a call made before it switched.
  bool get isForProduction =>
      debugIsProductionUrl(urlController.text, DebugKitRuntime.config);

  String get method => widget.call.method.toUpperCase();

  bool get hasBody => DebugNetworkResender.sendsBody(method);

  /// Whether what Send would send still holds a masked value.
  bool get hasMaskedValues => DebugNetworkResender.wouldSendMaskedValue(
    method: method,
    url: urlController.text,
    bodyText: bodyController.text,
  );

  @override
  void initState() {
    super.initState();
    urlController.addListener(_refresh);
    bodyController.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    urlController.dispose();
    bodyController.dispose();
    super.dispose();
  }

  bool get canResend => DebugNetworkResender.canResend(widget.call);

  late final List<String> droppedHeaders =
      DebugNetworkResender.droppedMaskedHeaders(widget.call);

  bool get hasSendableUrl =>
      DebugNetworkResender.isSendableUrl(urlController.text);

  /// Whether the call may be sent: never in prod or to it, nor in a QA
  /// build, nor with a masked value left, a body that was not kept, or a URL
  /// that is not a full one.
  bool get isSendAllowed =>
      !isProd &&
      !isForProduction &&
      !DebugKitRuntime.isQaBuild &&
      !hasMaskedValues &&
      canResend &&
      hasSendableUrl;

  Future<void> send() async {
    // Checked here too, not only on the button: any way into send() must
    // respect it.
    if (!isSendAllowed) return;
    final sendRequest = DebugKitRuntime.config.requestSender;
    if (sendRequest == null) {
      DkToast.showError(context, 'The app gave the kit no request sender.');
      return;
    }
    if (method != 'GET') {
      final isConfirmed = await DkBottomSheet.show<bool>(
        context: context,
        isScrollControlled: true,
        child: DebugConfirmSheet(
          title: 'Send $method again?',
          message:
              'The backend runs it again. A transfer, payment or '
              'provisioning request would happen a second time.',
          confirmLabel: 'Send',
        ),
      );
      if (isConfirmed != true || !mounted) return;
    }

    setState(() => isSending = true);
    final resender = DebugNetworkResender(sendRequest);
    try {
      await resender.resend(
        widget.call,
        url: urlController.text,
        bodyText: bodyController.text,
      );
      if (!mounted) return;
      DkToast.showSuccess(context, 'Sent. The new call is in the list.');
      Navigator.of(context).pop();
    } on DebugResendRefused catch (refusal) {
      if (!mounted) return;
      DkToast.showError(context, 'Not sent: $refusal');
    } catch (error, stackTrace) {
      // From the app's request sender: the request may or may not have
      // left.
      DebugKitRuntime.talker.error('Edit and resend failed', error, stackTrace);
      if (!mounted) return;
      final reason = SensitiveDataRedactor.standard.truncateAndMask('$error');
      DkToast.showError(context, 'Resend failed: $reason');
    } finally {
      if (mounted) setState(() => isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DkPanelPage(
      title: const DkText('Edit and resend', style: DkTextStyle.titleLg),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugKeyValueBlock(entries: {'Method': method}),
          DkSpacing.verticalSpaceMd,
          DkTextField(
            controller: urlController,
            label: 'URL',
            maxLines: 4,
            minLines: 1,
            keyboardType: TextInputType.url,
            textStyle: DkTypography.code.copyWith(color: DkColors.white),
            fillColor: DkColors.gray950,
          ),
          if (isProd) ...[
            DkSpacing.verticalSpaceMd,
            const DkText(
              'Resending is turned off in prod.',
              color: DkTextColor.error,
              style: DkTextStyle.bodyMedium,
            ),
          ] else if (isForProduction) ...[
            DkSpacing.verticalSpaceMd,
            const DkText(
              'This URL is production: nothing is sent to it again.',
              color: DkTextColor.error,
              style: DkTextStyle.bodyMedium,
            ),
          ] else if (DebugKitRuntime.isQaBuild) ...[
            DkSpacing.verticalSpaceMd,
            const DkText(
              'Resending is turned off in QA builds.',
              color: DkTextColor.error,
              style: DkTextStyle.bodyMedium,
            ),
          ] else if (!canResend) ...[
            DkSpacing.verticalSpaceMd,
            const DkText(
              'Its form data or binary body was not kept, so it cannot '
              'be sent again. Repeat it from the app.',
              color: DkTextColor.warning,
              style: DkTextStyle.bodyMedium,
            ),
          ] else if (!hasSendableUrl) ...[
            DkSpacing.verticalSpaceMd,
            const DkText(
              'Enter the full URL (https://host/path).',
              color: DkTextColor.warning,
              style: DkTextStyle.bodyMedium,
            ),
          ] else if (hasMaskedValues) ...[
            DkSpacing.verticalSpaceMd,
            const DkText(
              'This request holds masked values ((redacted) or ****1234). '
              'Replace them with real ones to send it.',
              color: DkTextColor.warning,
              style: DkTextStyle.bodyMedium,
            ),
          ],
          if (droppedHeaders.isNotEmpty) ...[
            DkSpacing.verticalSpaceMd,
            DkText(
              'Sent without these masked headers: '
              '${droppedHeaders.join(', ')}. If the backend needs them, '
              'repeat the call from the app.',
              color: DkTextColor.warning,
              style: DkTextStyle.bodyMedium,
            ),
          ],
          if (hasBody && canResend) ...[
            DkSpacing.verticalSpaceMd,
            DebugPayloadEditor(controller: bodyController),
          ],
          DkSpacing.verticalSpaceLg,
          DkButton.primary(
            text: 'Send',
            isFullWidth: true,
            isLoading: isSending,
            onPressed: isSendAllowed && !isSending ? send : null,
          ),
        ],
      ),
    );
  }
}
