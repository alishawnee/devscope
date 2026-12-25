// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;

/// Talker's buttons by their icons, in every talker_flutter the kit allows:
/// 5.3 and below and 5.4 and up (redesigned screen, other icons).
Finder _anyIcon(Set<IconData> icons) => find.byWidgetPredicate(
  (widget) => widget is Icon && icons.contains(widget.icon),
);

/// The copy button of a log line.
final Finder talkerCopyButton = _anyIcon({Icons.copy, Icons.copy_rounded});

/// The app bar button that opens Talker's settings sheet.
final Finder talkerSettingsButton = _anyIcon({
  Icons.settings_rounded,
  Icons.tune_rounded,
});

/// The app bar button that opens Talker's actions sheet.
final Finder talkerActionsButton = _anyIcon({
  Icons.menu_rounded,
  Icons.more_horiz_rounded,
});

/// A Scaffold of either library.
final Finder anyScaffold = find.byWidgetPredicate(
  (widget) => widget is Scaffold || widget is mui.Scaffold,
);
