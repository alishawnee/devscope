import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/widgets/debug_network_outcome_color.dart';
import 'package:devscope/src/redaction/debug_http_redactor.dart';
import 'package:devscope/src/shared/debug_file_size.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_code_block.dart';
import 'package:devscope/src/ui/widgets/debug_json_tree.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Everything captured about one call, in cards: the overview, then the
/// request and response headers and bodies (pretty-printed here, on demand).
class DebugNetworkCallDetails extends StatelessWidget {
  const DebugNetworkCallDetails({super.key, required this.call});

  final DebugNetworkCall call;

  static const DebugHttpRedactor _httpRedactor = DebugHttpRedactor();

  @override
  Widget build(BuildContext context) {
    final overview = {
      'Method': call.method,
      'URL': call.url,
      'Status':
          call.statusCode?.toString() ??
          (call.isPending ? 'Pending' : call.errorDescription ?? 'Failed'),
      'Started': call.startedAt.toLocal().toString(),
      'Screen': ?call.screenLocation,
      if (call.duration case final duration?)
        'Duration': '${duration.inMilliseconds} ms',
      if (call.responseSizeBytes case final size?)
        'Size': debugFileSizeLabel(size),
      'Request id': ?call.requestId,
      'Injected by chaos': ?call.injectedFault,
      'Mocked by': ?call.mock,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DebugSectionCard(
          title: 'Overview',
          icon: Icons.info_outline,
          iconColor: call.outcome.color,
          child: DebugKeyValueBlock(entries: overview),
        ),
        DkSpacing.verticalSpaceMd,
        DebugSectionCard(
          title: 'Request headers',
          icon: Icons.upload_outlined,
          iconColor: DkColors.info,
          child: DebugKeyValueBlock(entries: call.requestHeaders),
        ),
        DkSpacing.verticalSpaceMd,
        DebugSectionCard(
          title: 'Request body',
          icon: Icons.data_object,
          iconColor: DkColors.info,
          child: _bodyView(call.requestBody),
        ),
        DkSpacing.verticalSpaceMd,
        DebugSectionCard(
          title: 'Response headers',
          icon: Icons.download_outlined,
          iconColor: call.outcome.color,
          child: DebugKeyValueBlock(entries: call.responseHeaders),
        ),
        DkSpacing.verticalSpaceMd,
        DebugSectionCard(
          title: 'Response body',
          icon: Icons.data_object,
          iconColor: call.outcome.color,
          child: _bodyView(call.responseBody),
        ),
      ],
    );
  }

  /// JSON as a collapsible tree; anything else as text.
  static Widget _bodyView(Object? body) {
    final json = DebugJsonTree.tryDecode(body);
    if (json == null) {
      return DebugCodeBlock(content: _httpRedactor.describeBody(body));
    }
    return DebugJsonTree(data: json);
  }
}
