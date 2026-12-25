import 'dart:math' as math;

import 'package:devscope/src/kit/debug_panel_state.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui_overrides/debug_screen_size.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Lays [child] out on a screen of [screenSize], in the middle of the real
/// one: at its true size when it fits, else shrunk. Its media query is that
/// screen's, with the part of the notch and of the keyboard that covers it.
///
/// Much shrunk, the bug button is too small to tap: an Exit button of the
/// usual size then shows below the app or beside it, where there is room.
class DebugScreenSizeFrame extends StatelessWidget {
  const DebugScreenSizeFrame({
    super.key,
    required this.screenSize,
    required this.onExit,
    required this.child,
    this.hidesExit = false,
  });

  final DebugScreenSize screenSize;
  final VoidCallback onExit;
  final bool hidesExit;
  final Widget child;

  /// Under this scale the Exit button shows.
  static const double _exitScale = 0.75;

  /// The room the Exit button needs beside the app, and the width it needs
  /// there for its text.
  static const double _exitRoom = 60;
  static const double _exitTextRoom = 96;

  @override
  Widget build(BuildContext context) {
    final real = MediaQuery.of(context);
    final size = screenSize.size;
    final scale = screenSize.scaleOn(real.size);
    final shown = size * scale;
    final sideGap = math.max(0.0, (real.size.width - shown.width) / 2);
    final endGap = math.max(0.0, (real.size.height - shown.height) / 2);
    EdgeInsets covering(EdgeInsets insets) => EdgeInsets.fromLTRB(
      math.max(0, insets.left - sideGap) / scale,
      math.max(0, insets.top - endGap) / scale,
      math.max(0, insets.right - sideGap) / scale,
      math.max(0, insets.bottom - endGap) / scale,
    );
    return ColoredBox(
      color: DkColors.gray500,
      child: Stack(
        textDirection: TextDirection.ltr,
        children: [
          Center(
            child: SizedBox.fromSize(
              size: shown,
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.fromSize(
                  size: size,
                  child: MediaQuery(
                    data: real.copyWith(
                      size: size,
                      padding: covering(real.padding),
                      viewPadding: covering(real.viewPadding),
                      viewInsets: covering(real.viewInsets),
                      systemGestureInsets: covering(real.systemGestureInsets),
                      displayFeatures: const [],
                    ),
                    child: DebugShownScreen(child: ClipRect(child: child)),
                  ),
                ),
              ),
            ),
          ),
          if (scale < _exitScale && !hidesExit)
            _exitButton(real.padding, sideGap, endGap),
        ],
      ),
    );
  }

  Widget _exitButton(EdgeInsets padding, double sideGap, double endGap) {
    final roomBelow = endGap - padding.bottom;
    final roomBeside = sideGap - padding.right;
    final text = '${screenSize.label}, ${screenSize.dimensions} · Exit';
    if (roomBelow >= _exitRoom) {
      return Positioned(
        left: 0,
        right: 0,
        bottom: padding.bottom,
        height: roomBelow,
        child: Center(
          child: _ScreenSizeExitButton(text: text, onTap: onExit),
        ),
      );
    }
    if (roomBeside >= _exitRoom) {
      return Positioned(
        top: 0,
        bottom: 0,
        right: padding.right,
        width: roomBeside,
        child: Center(
          child: _ScreenSizeExitButton(
            text: roomBeside >= _exitTextRoom ? text : null,
            onTap: onExit,
          ),
        ),
      );
    }
    // No room: over a corner of the app, as small as can be tapped.
    return Positioned(
      right: padding.right,
      bottom: padding.bottom,
      child: _ScreenSizeExitButton(text: null, onTap: onExit),
    );
  }
}

/// Marks the screen the app is laid out on, for the widget inspector to
/// measure from.
class DebugShownScreen extends StatelessWidget {
  const DebugShownScreen({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Back to the real screen; a cross when it has no [text].
class _ScreenSizeExitButton extends StatelessWidget
    implements DebugPanelOverlayWidget {
  const _ScreenSizeExitButton({required this.text, required this.onTap});

  final String? text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    // Clear of the app and of the edge of the screen.
    return Padding(
      padding: DkSpacing.space2.allInsets,
      child: Material(
        color: DkColors.gray900,
        borderRadius: DkRadius.lg,
        child: InkWell(
          borderRadius: DkRadius.lg,
          onTap: onTap,
          child: Padding(
            padding: DkSpacing.space3.allInsets,
            child: text == null
                ? const Icon(
                    Icons.close,
                    semanticLabel: 'Exit the screen size',
                    size: DkIconSize.sm,
                    color: DkColors.white,
                  )
                : DkText(
                    text,
                    color: DkTextColor.primary,
                    textAlign: TextAlign.center,
                    style: DkTextStyle.caption,
                  ),
          ),
        ),
      ),
    );
  }
}
