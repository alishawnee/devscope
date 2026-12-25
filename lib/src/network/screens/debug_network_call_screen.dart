import 'dart:convert';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/network/capture/debug_network_log.dart';
import 'package:devscope/src/network/chaos/debug_network_chaos.dart';
import 'package:devscope/src/network/export/debug_network_curl.dart';
import 'package:devscope/src/network/export/debug_network_har_sharer.dart';
import 'package:devscope/src/network/export/debug_network_mock_file_sharer.dart';
import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/replay/debug_network_resender.dart';
import 'package:devscope/src/network/screens/debug_network_resend_screen.dart';
import 'package:devscope/src/network/widgets/debug_network_call_details.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/shared/debug_share_origin.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/debug_kit_route.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One captured call: its overview, headers and bodies, with Copy as cURL
/// and Resend. A pending call updates when it completes.
class DebugNetworkCallScreen extends StatefulWidget {
  const DebugNetworkCallScreen({
    super.key,
    required this.callId,
    this.networkLog,
    this.chaos,
  });

  /// [DebugNetworkLog.instance] when null.
  final DebugNetworkLog? networkLog;

  /// [DebugNetworkChaos.instance] when null.
  final DebugNetworkChaos? chaos;

  final int callId;

  @override
  State<DebugNetworkCallScreen> createState() => _DebugNetworkCallScreenState();
}

class _DebugNetworkCallScreenState extends State<DebugNetworkCallScreen>
    with DebugDarkModeWhileOpen {
  static const DebugHttpRedactor _httpRedactor = DebugHttpRedactor();

  final GlobalKey shareButtonKey = GlobalKey();
  final GlobalKey mockFileButtonKey = GlobalKey();

  /// Shares [call] as HAR, the share sheet anchored to the share button.
  Future<void> shareAsHar(DebugNetworkCall call) {
    final origin = debugShareOriginOf(shareButtonKey.currentContext);
    return shareDebugNetworkHarFrom(context, [
      call,
    ], sharePositionOrigin: origin);
  }

  /// Shares [call]'s answer as a file for the app's mocks folder.
  Future<void> shareAsMockFile(DebugNetworkCall call) {
    final origin = debugShareOriginOf(mockFileButtonKey.currentContext);
    return shareDebugNetworkMockFileFrom(
      context,
      call,
      sharePositionOrigin: origin,
    );
  }

  Future<void> copyCurl(DebugNetworkCall call) async {
    await Clipboard.setData(ClipboardData(text: debugCurlCommandFor(call)));
    if (!mounted) return;
    DkToast.showSuccess(context, 'Copied as cURL (masked values included)');
  }

  /// The response body as shown (masked), for a ticket or a chat.
  Future<void> copyResponseBody(DebugNetworkCall call) async {
    await Clipboard.setData(
      ClipboardData(text: _httpRedactor.describeBody(call.responseBody)),
    );
    if (!mounted) return;
    DkToast.showSuccess(context, 'Response body copied (masked)');
  }

  /// Answers every later request to this path with this call's status and
  /// body (a network chaos rule), to replay a state without the backend.
  /// The body is the masked one. Only this exact path is answered, not the
  /// paths below it; a path with a masked segment (a phone number shown as
  /// `****4567`) would never match a real request, so it is refused.
  void mockThisResponse(DebugNetworkCall call) {
    final statusCode = call.statusCode;
    if (statusCode == null) return;
    if (DebugHttpRedactor.isDescribedOnly(call.responseBody)) {
      DkToast.showError(
        context,
        'Only a part of this answer was kept, so it cannot be a mock.',
      );
      return;
    }
    final path = call.path;
    if (DebugNetworkResender.containsMask(path)) {
      DkToast.showError(
        context,
        'This path holds a masked value, so a rule for it would never '
        'match. Add one by hand in Network chaos.',
      );
      return;
    }
    (widget.chaos ?? DebugNetworkChaos.instance).addMockRule(
      path: path,
      isExactPath: true,
      statusCode: statusCode,
      body: _mockBodyOf(call),
    );
    DkToast.showSuccess(
      context,
      'Requests to $path now get this response (Network chaos)',
    );
  }

  /// The kept body as Network chaos answers it. A JSON string is shown
  /// without its quotes: `123` would come back as a number.
  static String _mockBodyOf(DebugNetworkCall call) {
    final body = call.responseBody;
    if (body == null) return '';
    if (body is! String) return _httpRedactor.describeBody(body);
    final contentType = call.responseHeaders.entries
        .where((header) => header.key.toLowerCase() == 'content-type')
        .map((header) => header.value.toLowerCase())
        .firstOrNull;
    final isJson = contentType == null || contentType.contains('json');
    return isJson && DebugHttpRedactor.decodeJsonOrText(body) != body
        ? jsonEncode(body)
        : body;
  }

  void openResend(DebugNetworkCall call) {
    Navigator.of(context).push(
      debugKitRoute<void>(
        builder: (context) => DebugNetworkResendScreen(call: call),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final networkLog = widget.networkLog ?? DebugNetworkLog.instance;

    return ListenableBuilder(
      listenable: networkLog,
      builder: (context, _) {
        final call = networkLog.callById(widget.callId);
        return DkPanelPage(
          title: DkText(
            call == null ? 'Call' : '${call.method} ${call.path}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DkTextStyle.titleLg,
          ),
          actions: [
            DkIconButton.sm(
              icon: Icons.terminal,
              tooltip: 'Copy as cURL',
              iconColor: DkColors.white,
              onPressed: call == null ? null : () => copyCurl(call),
            ),
            DkIconButton.sm(
              icon: Icons.content_copy,
              tooltip: 'Copy the response body',
              iconColor: DkColors.white,
              onPressed: call == null ? null : () => copyResponseBody(call),
            ),
            DkIconButton.sm(
              key: shareButtonKey,
              icon: Icons.ios_share_outlined,
              tooltip: 'Share this call as HAR',
              iconColor: DkColors.white,
              onPressed: call == null ? null : () => shareAsHar(call),
            ),
            DkIconButton.sm(
              icon: Icons.push_pin_outlined,
              tooltip: 'Mock this response',
              iconColor: DkColors.white,
              onPressed: call?.statusCode == null
                  ? null
                  : () => mockThisResponse(call!),
            ),
            // Edit and resend is off in a QA build: it runs real requests
            // with the tester's sign-in.
            if (DebugKitRuntime.config.requestSender != null &&
                !DebugKitRuntime.isQaBuild)
              DkIconButton.sm(
                icon: Icons.replay,
                tooltip: 'Edit and resend',
                iconColor: DkColors.white,
                onPressed: call == null ? null : () => openResend(call),
              ),
          ],
          body: call == null
              ? const Center(
                  child: DkText(
                    'This call was cleared or dropped from the list.',
                    color: DkTextColor.tertiary,
                    style: DkTextStyle.body,
                  ),
                )
              : SingleChildScrollView(
                  padding: DkSpacing.space4.allInsets,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (call.statusCode != null) ...[
                        DkButton.secondary(
                          key: mockFileButtonKey,
                          text: 'Share as mock file',
                          icon: Icons.note_add_outlined,
                          size: DkButtonSize.small,
                          isFullWidth: true,
                          onPressed: () => shareAsMockFile(call),
                        ),
                        DkSpacing.verticalSpaceMd,
                      ],
                      DebugNetworkCallDetails(call: call),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
