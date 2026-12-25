import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Turns the app dark while a debug page is open, and back after, through
/// the app's `DevScopeConfig.readThemeMode` / `writeThemeMode`, which
/// `DevScope.configure` hands over with [useThemeMode] (nothing happens
/// without them), so the status bar matches the dark pages.
///
/// Each open debug page holds the lock ([enter] / [exit], through
/// `DebugDarkModeWhileOpen`); the app's own theme mode is restored when the
/// last one closes.
abstract final class DebugDarkModeLock {
  static ThemeMode? _appThemeMode;
  static int _holderCount = 0;
  static ThemeMode Function()? _readThemeMode;
  static void Function(ThemeMode themeMode)? _writeThemeMode;

  /// The app's way to read and write its theme mode; both or neither.
  static void useThemeMode({
    required ThemeMode Function()? read,
    required void Function(ThemeMode themeMode)? write,
  }) {
    _readThemeMode = read;
    _writeThemeMode = write;
  }

  /// The app's theme mode now, or null when the app gave no reader or its
  /// reader threw (logged once).
  static ThemeMode? readAppThemeMode() {
    try {
      return _readThemeMode?.call();
    } catch (error, stackTrace) {
      debugReportFailedCallback(
        DebugKitRuntime.config,
        'readThemeMode',
        error,
        stackTrace,
      );
      return null;
    }
  }

  /// The theme mode the app goes back to when the last debug page closes:
  /// the one it had before the panel turned it dark.
  static ThemeMode? get appThemeMode => _appThemeMode;

  /// Sets the theme mode the app goes back to (the tester picked another
  /// one in the panel).
  static void setAppThemeMode(ThemeMode mode) => _appThemeMode = mode;

  /// A debug page opened.
  static void enter() {
    final writeThemeMode = _writeThemeMode;
    if (_readThemeMode == null || writeThemeMode == null) return;
    if (_holderCount == 0) _appThemeMode = readAppThemeMode();
    _holderCount++;

    // An unknown theme could not be restored: leave the app as it is.
    final appThemeMode = _appThemeMode;
    if (appThemeMode != null && appThemeMode != ThemeMode.dark) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final themeMode = readAppThemeMode();
        if (themeMode != null && themeMode != ThemeMode.dark) {
          writeThemeMode(ThemeMode.dark);
        }
      });
    }
  }

  /// A debug page closed.
  static void exit() {
    final writeThemeMode = _writeThemeMode;
    if (writeThemeMode == null || _holderCount == 0) return;
    _holderCount--;
    if (_holderCount > 0) return;
    final restoredTheme = _appThemeMode;
    if (restoredTheme != null && restoredTheme != ThemeMode.dark) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        writeThemeMode(restoredTheme);
      });
    }
  }

  /// Gives the app its own theme mode back now, with the debug pages still
  /// open, and leaves nothing to restore when they close: for a tool that
  /// erases the app's data, after which the old theme must not be saved
  /// again.
  static void restoreNow() {
    final writeThemeMode = _writeThemeMode;
    final themeMode = _appThemeMode;
    if (writeThemeMode == null || themeMode == null || _holderCount == 0) {
      return;
    }
    _appThemeMode = ThemeMode.dark;
    if (themeMode == ThemeMode.dark) return;
    try {
      writeThemeMode(themeMode);
    } catch (error, stackTrace) {
      debugReportFailedCallback(
        DebugKitRuntime.config,
        'writeThemeMode',
        error,
        stackTrace,
      );
    }
  }

  /// Forgets the app's theme mode, its reader and writer, and the open
  /// pages; for `DevScope.reset`.
  static void reset() {
    _appThemeMode = null;
    _holderCount = 0;
    _readThemeMode = null;
    _writeThemeMode = null;
  }
}

/// The brightness the app itself uses (not the debug pages'), from the
/// theme mode it had before the panel turned it dark.
Brightness debugAppBrightness(BuildContext context) {
  final themeMode =
      DebugDarkModeLock.appThemeMode ??
      DebugDarkModeLock.readAppThemeMode() ??
      ThemeMode.system;
  return switch (themeMode) {
    ThemeMode.dark => Brightness.dark,
    ThemeMode.light => Brightness.light,
    ThemeMode.system => MediaQuery.platformBrightnessOf(context),
  };
}
