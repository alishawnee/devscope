import 'package:devscope/src/kit/debug_module.dart';
import 'package:devscope/src/timeline/debug_timeline.dart';
import 'package:devscope/src/timeline/debug_timeline_screen.dart';
import 'package:devscope/src/ui/dk_ui.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// What the tester did, in order: screens, taps, calls, errors, app state.
class DebugTimelineModule extends DebugModule {
  const DebugTimelineModule();

  @override
  Color get accentColor => DkColors.toolIndigo;

  @override
  String get id => 'timeline';

  @override
  String get title => 'Timeline';

  @override
  IconData get icon => Icons.timeline;

  @override
  String? get statusLabel => '${DebugTimeline.instance.events.length}';

  @override
  Listenable? get statusListenable => DebugTimeline.instance;

  @override
  Widget build(BuildContext context) => const DebugTimelineScreen();
}
