import 'package:devscope/src/network/models/debug_network_call.dart';
import 'package:devscope/src/network/widgets/debug_network_outcome_color.dart';
import 'package:devscope/src/shared/debug_file_size.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// A short, single-line label for a call that failed without a status,
/// from its [errorDescription]: `TIMEOUT`, `OFFLINE`, `CANCEL`, `CERT`, or
/// `ERR` for anything else.
String debugNetworkErrorLabel(String? errorDescription) {
  final text = errorDescription?.toLowerCase() ?? '';
  if (text.contains('timeout') || text.contains('timed out')) {
    return 'TIMEOUT';
  }
  if (text.contains('cancel')) return 'CANCEL';
  if (text.contains('certificate') || text.contains('handshake')) {
    return 'CERT';
  }
  const offlineHints = [
    'offline',
    'no connection',
    'connection error',
    'connection refused',
    'connection reset',
    'failed host lookup',
    'socketexception',
    'network is unreachable',
  ];
  if (offlineHints.any(text.contains)) return 'OFFLINE';
  return 'ERR';
}

/// One captured call in the inspector's list: status, method, path, host,
/// duration and size.
class DebugNetworkCallTile extends StatelessWidget {
  const DebugNetworkCallTile({
    super.key,
    required this.call,
    required this.onTap,
  });

  final DebugNetworkCall call;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outcomeColor = call.outcome.color;
    final statusLabel =
        call.statusCode?.toString() ??
        (call.isPending ? '…' : debugNetworkErrorLabel(call.errorDescription));
    // The short label hides why the call failed: the tooltip and the
    // semantics keep the full text.
    final statusDescription = call.statusCode == null && !call.isPending
        ? call.errorDescription ?? 'Failed'
        : null;
    final details = [
      call.screenLocation ?? call.host,
      if (call.duration case final duration?) '${duration.inMilliseconds} ms',
      if (call.responseSizeBytes case final size?) debugFileSizeLabel(size),
      if (call.injectedFault case final fault?) 'injected: $fault',
      if (call.mock case final mock?) 'MOCK $mock',
    ].where((detail) => detail.isNotEmpty).join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: DkSpacing.space4,
          vertical: DkSpacing.space3,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: DkSpacing.space16,
              child: _StatusLabel(
                label: statusLabel,
                description: statusDescription,
                color: outcomeColor,
              ),
            ),
            DkSpacing.horizontalSpaceSm,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DkText(
                    '${call.method} ${call.path}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.bodyMedium,
                  ),
                  DkSpacing.verticalSpace(DkSpacing.space1),
                  DkText(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The status column: one line, scaled down to fit. A failed call's full
/// [description] is its tooltip and its semantics label.
class _StatusLabel extends StatelessWidget {
  const _StatusLabel({
    required this.label,
    required this.description,
    required this.color,
  });

  final String label;
  final String? description;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: DkText(
        label,
        customColor: color,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DkTextStyle.titleSm,
      ),
    );
    final description = this.description;
    if (description == null) return text;
    return Tooltip(
      message: description,
      excludeFromSemantics: true,
      child: Semantics(
        label: 'Failed: $description',
        excludeSemantics: true,
        child: text,
      ),
    );
  }
}
