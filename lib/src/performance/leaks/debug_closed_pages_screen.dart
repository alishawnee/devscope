import 'package:devscope/src/deep_links/debug_deep_links_screen.dart'
    show debugClockTime;
import 'package:devscope/src/performance/leaks/debug_closed_pages.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Checks which closed pages are still in memory ([DebugClosedPages]).
class DebugClosedPagesScreen extends StatefulWidget {
  const DebugClosedPagesScreen({super.key, this.closedPages});

  /// [DebugClosedPages.instance] when null.
  final DebugClosedPages? closedPages;

  @override
  State<DebugClosedPagesScreen> createState() => _DebugClosedPagesScreenState();
}

class _DebugClosedPagesScreenState extends State<DebugClosedPagesScreen>
    with DebugDarkModeWhileOpen {
  bool isChecking = false;
  bool hasTimedOut = false;

  /// Null until the first check.
  List<DebugRetainedPage>? retained;

  DebugClosedPages get closedPages =>
      widget.closedPages ?? DebugClosedPages.instance;

  Future<void> check() async {
    setState(() => isChecking = true);
    final found = await closedPages.check();
    if (!mounted) return;
    setState(() {
      isChecking = false;
      hasTimedOut = found == null;
      if (found != null) retained = found;
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = closedPages.closedPageCount;
    return DkPanelPage(
      title: const DkText('Closed pages', style: DkTextStyle.titleLg),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DkText(
            !closedPages.hasClosed
                ? 'No page was closed yet. Open and close one a few times, '
                      'then check. The app tells of them with '
                      'DevScope.navigatorObserver().'
                : count == 0
                ? 'Only dialogs, sheets or menus closed so far. They are '
                      'checked too.'
                : '$count ${count == 1 ? 'page' : 'pages'} closed so far. '
                      'Open and close a page a few times, then check: one '
                      'that leaks stays each time.',
            style: DkTextStyle.caption,
          ),
          DkSpacing.verticalSpaceMd,
          DkButton.primary(
            text: 'Check the memory',
            isFullWidth: true,
            isLoading: isChecking,
            onPressed: isChecking || !closedPages.hasClosed ? null : check,
          ),
          DkSpacing.verticalSpaceMd,
          if (hasTimedOut)
            const DkText(
              'The memory was not freed in time, so nothing can be said. Try '
              'again.',
              color: DkTextColor.warning,
              style: DkTextStyle.bodyMedium,
            )
          else if (retained case final retained?) ...[
            if (retained.isEmpty)
              const DkText(
                'Every closed page left the memory.',
                style: DkTextStyle.bodyMedium,
              ),
            for (final page in retained) ...[
              _RetainedCard(page),
              DkSpacing.verticalSpaceMd,
            ],
            if (retained.isNotEmpty)
              const DkText(
                'Look in its dispose(), and in those of the widgets that stayed '
                'with it: a listener, a timer, a stream '
                'subscription or a controller that is not cancelled there, or '
                'its BuildContext kept somewhere.',
                color: DkTextColor.tertiary,
                style: DkTextStyle.caption,
              ),
          ],
        ],
      ),
    );
  }
}

class _RetainedCard extends StatelessWidget {
  const _RetainedCard(this.retained);

  final DebugRetainedPage retained;

  @override
  Widget build(BuildContext context) {
    return DebugSectionCard(
      title: retained.name,
      icon: retained.isLeak ? Icons.warning_amber_outlined : Icons.help_outline,
      iconColor: retained.isLeak ? DkColors.error : DkColors.warning,
      child: DkText(
        [
          retained.isUnnamed
              ? '${retained.closeCount} still in memory. Give their routes a '
                    'name to tell them apart.'
              : retained.isLeak
              ? 'Still in memory after ${retained.closeCount} closings: a leak.'
              : 'Still in memory after one closing. Flutter can keep the last '
                    'page a while: open and close it again, then check.',
          if (retained.routeNames.isNotEmpty)
            'Route: ${retained.routeNames.join(', ')}',
          if (retained.widgetNames.isNotEmpty)
            'Stayed with it: ${retained.widgetNames.join(', ')}',
          'Last closed at ${debugClockTime(retained.lastClosedAt)}',
        ].join('\n'),
        color: retained.isLeak ? DkTextColor.error : DkTextColor.warning,
        style: DkTextStyle.caption,
      ),
    );
  }
}
