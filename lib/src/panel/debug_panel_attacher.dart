import 'dart:async';

import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_kit.dart';
import 'package:devscope/src/panel/debug_bug_button.dart';
import 'package:devscope/src/panel/debug_panel_opener.dart';
import 'package:devscope/src/restart/debug_app_restart.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Puts the bug button on a navigator's overlay.
abstract final class DebugPanelAttacher {
  static OverlayEntry? _entry;

  /// The overlay [_entry] sits in.
  static OverlayState? _entryOverlay;
  static GlobalKey<NavigatorState>? _navigatorKey;

  /// The navigator the button was attached to; the panel opens on it.
  static GlobalKey<NavigatorState>? get navigatorKey => _navigatorKey;

  /// Retries after each frame until the navigator's overlay exists, for up
  /// to [_attachTimeLimit] whatever the refresh rate: a long animated splash
  /// or onboarding shown before the app's navigator is built still gets the
  /// button. Gives up with a warning in the logs.
  ///
  /// After a restart of the app ([DebugAppRestart.restarted]) the button is
  /// attached again to the same navigator key.
  static void attach(GlobalKey<NavigatorState> navigatorKey) {
    if (!DebugKit.isEnabled) return;
    DebugAppRestart.instance.restarted
      ..removeListener(_attachAgainAfterRestart)
      ..addListener(_attachAgainAfterRestart);
    _attach(navigatorKey, DateTime.now().add(_attachTimeLimit));
  }

  static void _attachAgainAfterRestart() {
    if (_navigatorKey case final key?) attach(key);
  }

  static void _attach(
    GlobalKey<NavigatorState> navigatorKey,
    DateTime giveUpAt,
  ) {
    _navigatorKey = navigatorKey;

    final overlay = navigatorKey.currentState?.overlay;
    if (overlay == null || !overlay.mounted) {
      if (DateTime.now().isAfter(giveUpAt)) {
        DebugKitRuntime.talker.warning(
          'Debug panel: the navigator given to DevScope.attach never got '
          'an overlay, so the bug button is not shown. Pass the navigatorKey '
          'the app\'s MaterialApp or GoRouter uses.',
        );
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // A later attach (another navigator) replaces this one.
        if (_navigatorKey != navigatorKey) return;
        _attach(navigatorKey, giveUpAt);
      });
      // An idle app draws no frame by itself: ask for one, so the retry runs.
      WidgetsBinding.instance.scheduleFrame();
      return;
    }

    final currentEntry = _entry;
    if (currentEntry != null) {
      // Already on this navigator: nothing to do. On another one (the app
      // attached a second navigator): move the button with the panel.
      if (currentEntry.mounted && identical(_entryOverlay, overlay)) return;
      if (currentEntry.mounted) currentEntry.remove();
      _entry = null;
    }

    final entry = OverlayEntry(builder: (context) => const DebugBugButton());
    _entry = entry;
    _entryOverlay = overlay;
    overlay.insert(entry);
  }

  /// Opens the panel on the attached navigator as a tap on the bug button
  /// does, keeping the screen for the bug report first, whether or not the
  /// button is shown.
  static Future<void> openPanel() async {
    final navigator = _navigatorKey?.currentState;
    if (navigator == null) return;
    await DebugPanelOpener.open(navigator);
  }

  static void removeBugButton() {
    _entry?.remove();
    _entry = null;
    _entryOverlay = null;
  }

  /// Removes the button and forgets the navigator; for `DevScope.reset`.
  static void reset() {
    DebugAppRestart.instance.restarted.removeListener(_attachAgainAfterRestart);
    removeBugButton();
    _navigatorKey = null;
  }

  static const Duration _attachTimeLimit = Duration(minutes: 2);
}
