import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Turns the app dark while this debug page is open ([DebugDarkModeLock]),
/// so the status bar matches the page. Mix it into an app module's page
/// state.
mixin DebugDarkModeWhileOpen<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    DebugDarkModeLock.enter();
  }

  @override
  void dispose() {
    DebugDarkModeLock.exit();
    super.dispose();
  }
}
