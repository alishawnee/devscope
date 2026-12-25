import 'dart:convert';
import 'dart:math' as math;

import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A collapsible view of decoded JSON (maps, lists and values): tap a key
/// to open or close it, long-press any row to copy its value as JSON.
/// Objects and lists show their size while closed, so a large response
/// (a profile, a scan result) can be read one branch at a time.
///
/// Values are shown as given: pass data that is already masked.
class DebugJsonTree extends StatelessWidget {
  const DebugJsonTree({
    super.key,
    required this.data,
    this.initiallyExpandedDepth = 1,
  });

  /// Decoded JSON: a `Map`, a `List` or a single value.
  final Object? data;

  /// Branches up to this depth start open (the root is depth 0).
  final int initiallyExpandedDepth;

  /// Decodes [text] when it is a JSON object or list; null otherwise.
  static Object? tryDecode(Object? body) {
    if (body is Map || body is List) return body;
    if (body is! String) return null;
    final trimmed = body.trim();
    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) return null;
    try {
      final decoded = jsonDecode(trimmed);
      return decoded is Map || decoded is List ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return DebugJsonNode(
      label: null,
      value: data,
      depth: 0,
      initiallyExpandedDepth: initiallyExpandedDepth,
    );
  }
}

/// One key (or list index) and its value in a [DebugJsonTree].
class DebugJsonNode extends StatefulWidget {
  const DebugJsonNode({
    super.key,
    required this.label,
    required this.value,
    required this.depth,
    required this.initiallyExpandedDepth,
  });

  final String? label;
  final Object? value;
  final int depth;
  final int initiallyExpandedDepth;

  @override
  State<DebugJsonNode> createState() => _DebugJsonNodeState();
}

class _DebugJsonNodeState extends State<DebugJsonNode> {
  late bool isExpanded = widget.depth < widget.initiallyExpandedDepth;

  /// The children drawn: a big list (thousands of transactions) is shown a
  /// page at a time, so opening it never builds thousands of rows at once.
  int shownChildCount = childPageSize;

  static const int childPageSize = 100;

  static const double _indentPerDepth = DkSpacing.space3;

  Future<void> copyValue() async {
    final value = widget.value;
    final text = value is String
        ? value
        : const JsonEncoder.withIndent('  ').convert(value);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    DkToast.showSuccess(context, '${widget.label ?? 'Value'} copied');
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final children = switch (value) {
      final Map<dynamic, dynamic> map => [
        for (final entry in map.entries) ('${entry.key}', entry.value),
      ],
      final List<dynamic> list => [
        for (final (index, item) in list.indexed) ('[$index]', item),
      ],
      _ => null,
    };
    final indent = EdgeInsetsDirectional.only(
      start: widget.depth * _indentPerDepth,
    );

    if (children == null) {
      return Padding(
        padding: indent,
        child: GestureDetector(
          onLongPress: copyValue,
          child: Text.rich(
            TextSpan(
              children: [
                if (widget.label case final label?)
                  TextSpan(
                    text: '$label: ',
                    style: DkTypography.labelMdSemiBold.copyWith(
                      color: DkColors.gray300,
                    ),
                  ),
                TextSpan(
                  text: _describeLeaf(value),
                  style: DkTypography.code.copyWith(color: _leafColor(value)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final summary = value is Map
        ? '{${children.length}}'
        : '[${children.length}]';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: indent,
          child: InkWell(
            onTap: () => setState(() => isExpanded = !isExpanded),
            onLongPress: copyValue,
            child: Row(
              children: [
                Icon(
                  isExpanded ? Icons.expand_more : Icons.chevron_right,
                  size: DkIconSize.sm,
                  color: DkColors.gray300,
                ),
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (widget.label case final label?)
                          TextSpan(
                            text: '$label ',
                            style: DkTypography.labelMdSemiBold.copyWith(
                              color: DkColors.gray300,
                            ),
                          ),
                        TextSpan(
                          text: summary,
                          style: DkTypography.code.copyWith(
                            color: DkColors.gray500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (isExpanded) ...[
          for (final (childLabel, childValue) in children.take(shownChildCount))
            DebugJsonNode(
              label: childLabel,
              value: childValue,
              depth: widget.depth + 1,
              initiallyExpandedDepth: widget.initiallyExpandedDepth,
            ),
          if (children.length > shownChildCount)
            Padding(
              padding: EdgeInsetsDirectional.only(
                start: (widget.depth + 1) * _indentPerDepth,
              ),
              child: TextButton(
                onPressed: () =>
                    setState(() => shownChildCount += childPageSize),
                child: Text(
                  'Show ${math.min(childPageSize, children.length - shownChildCount)} '
                  'more (${children.length - shownChildCount} left)',
                  style: DkTypography.labelMdSemiBold.copyWith(
                    color: DkColors.info,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  static String _describeLeaf(Object? value) => switch (value) {
    null => 'null',
    final String text => '"$text"',
    _ => '$value',
  };

  static Color _leafColor(Object? value) => switch (value) {
    null => DkColors.gray500,
    String() => DkColors.success,
    num() => DkColors.info,
    bool() => DkColors.warning,
    _ => DkColors.white,
  };
}
