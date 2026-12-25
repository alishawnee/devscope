import 'package:devscope/src/config/debug_app_callbacks.dart';
import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/ui/debug_dark_mode_lock.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
import 'package:devscope/src/ui_overrides/debug_color_vision.dart';
import 'package:devscope/src/ui_overrides/debug_screen_size.dart';
import 'package:devscope/src/ui_overrides/debug_ui_overrides.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Changes how the app looks, to test layouts and accessibility: text scale up
/// to 2x, the screen size, the reading direction, light or dark theme, a color
/// vision simulation, cut-off texts, the spacing grid, layout bounds, slow
/// animations and the performance overlay. Held in memory. They apply to the
/// whole app, the debug panel included, except three: the panel stays left to
/// right and on the real screen, and its own texts are not checked.
class DebugUiOverridesScreen extends StatefulWidget {
  const DebugUiOverridesScreen({super.key, this.uiOverrides});

  /// [DebugUiOverrides.instance] when null.
  final DebugUiOverrides? uiOverrides;

  @override
  State<DebugUiOverridesScreen> createState() => _DebugUiOverridesScreenState();
}

class _DebugUiOverridesScreenState extends State<DebugUiOverridesScreen>
    with DebugDarkModeWhileOpen {
  static const List<bool> _offOn = [false, true];

  @override
  Widget build(BuildContext context) {
    final overrides = widget.uiOverrides ?? DebugUiOverrides.instance;
    final writeThemeMode = DebugKitRuntime.config.writeThemeMode;
    // The app is turned dark while this page is open, so the choice shown
    // is the theme it goes back to.
    final appThemeMode =
        DebugDarkModeLock.appThemeMode ??
        debugReadThemeMode(DebugKitRuntime.config);

    return ListenableBuilder(
      listenable: overrides,
      builder: (context, _) => DkPanelPage(
        title: const DkText('UI and accessibility', style: DkTextStyle.titleLg),
        actions: [
          DkIconButton.sm(
            icon: Icons.restart_alt,
            tooltip: 'Turn everything off',
            iconColor: DkColors.white,
            onPressed: overrides.isActive ? overrides.reset : null,
          ),
        ],
        body: ListView(
          padding: DkSpacing.space4.allInsets,
          children: [
            _section(
              'Text scale',
              Icons.format_size,
              DebugChoiceChips<double?>(
                choices: DebugUiOverrides.textScaleChoices,
                selectedChoice: overrides.textScale,
                labelOf: (textScale) =>
                    textScale == null ? 'Device' : '${textScale}x',
                onSelected: overrides.setTextScale,
              ),
            ),
            _section(
              'Screen size (when the panel closes)',
              Icons.devices,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DebugChoiceChips<DebugScreenSize?>(
                    choices: const [null, ...DebugScreenSize.values],
                    selectedChoice: overrides.screenSize,
                    labelOf: (screenSize) => screenSize == null
                        ? 'Device'
                        : '${screenSize.label} (${screenSize.dimensions})',
                    onSelected: overrides.setScreenSize,
                  ),
                  DkSpacing.verticalSpaceSm,
                  const DkText(
                    'A size read above MaterialApp (ScreenUtilInit there) or '
                    'from the view stays the real one.',
                    color: DkTextColor.tertiary,
                    style: DkTextStyle.caption,
                  ),
                ],
              ),
            ),
            _section(
              'Direction',
              Icons.format_textdirection_r_to_l,
              DebugChoiceChips<TextDirection?>(
                choices: const [null, TextDirection.ltr, TextDirection.rtl],
                selectedChoice: overrides.forcedDirection,
                labelOf: (direction) => switch (direction) {
                  null => 'Language',
                  TextDirection.ltr => 'Left to right',
                  TextDirection.rtl => 'Right to left',
                },
                onSelected: overrides.setForcedDirection,
              ),
            ),
            if (appThemeMode != null && writeThemeMode != null)
              _section(
                'Theme (when the panel closes)',
                Icons.dark_mode_outlined,
                DebugChoiceChips<ThemeMode>(
                  choices: const [ThemeMode.light, ThemeMode.dark],
                  selectedChoice: appThemeMode,
                  labelOf: (mode) => mode == ThemeMode.dark ? 'Dark' : 'Light',
                  onSelected: (mode) {
                    setState(() => DebugDarkModeLock.setAppThemeMode(mode));
                    if (mode == ThemeMode.dark) writeThemeMode(mode);
                  },
                ),
              ),
            _section(
              'Color vision',
              Icons.visibility_outlined,
              DebugChoiceChips<DebugColorVision>(
                choices: DebugColorVision.values,
                selectedChoice: overrides.colorVision,
                labelOf: (colorVision) => colorVision.label,
                onSelected: overrides.setColorVision,
              ),
            ),
            if (DebugUiOverrides.areDebugBuildToolsAvailable)
              _onOffSection(
                'Inspect a widget (tap it in the app)',
                Icons.ads_click,
                overrides.isInspectorOn,
                overrides.setInspectorOn,
              ),
            _onOffSection(
              'Tap targets under 48 × 48',
              Icons.touch_app_outlined,
              overrides.isTapTargetAuditShown,
              overrides.setTapTargetAuditShown,
            ),
            _onOffSection(
              'Cut-off text (when the panel closes)',
              Icons.short_text,
              overrides.isCutTextShown,
              overrides.setCutTextShown,
            ),
            _onOffSection(
              'Screen reader view',
              Icons.record_voice_over_outlined,
              overrides.isScreenReaderViewShown,
              overrides.setScreenReaderViewShown,
            ),
            _onOffSection(
              'Show taps (for screen recordings)',
              Icons.fingerprint,
              overrides.areTouchesShown,
              overrides.setTouchesShown,
            ),
            if (DebugUiOverrides.areDebugBuildToolsAvailable)
              _onOffSection(
                'Oversized images (drawn inverted)',
                Icons.image_not_supported_outlined,
                overrides.areOversizedImagesShown,
                overrides.setOversizedImagesShown,
              ),
            if (DebugUiOverrides.areDebugBuildToolsAvailable)
              _onOffSection(
                'Repaint rainbow',
                Icons.gradient,
                overrides.areRepaintsShown,
                overrides.setRepaintsShown,
              ),
            _onOffSection(
              'Spacing grid (8 px)',
              Icons.grid_4x4,
              overrides.isGridShown,
              overrides.setGridShown,
            ),
            if (DebugUiOverrides.areDebugBuildToolsAvailable)
              _onOffSection(
                'Layout bounds',
                Icons.border_outer,
                overrides.areLayoutBoundsShown,
                overrides.setLayoutBoundsShown,
              ),
            _onOffSection(
              'Slow animations (5x)',
              Icons.slow_motion_video,
              overrides.areAnimationsSlow,
              overrides.setAnimationsSlow,
            ),
            _onOffSection(
              'Performance overlay',
              Icons.speed,
              overrides.isPerformanceOverlayShown,
              overrides.setPerformanceOverlayShown,
            ),
            if (!DebugUiOverrides.areDebugBuildToolsAvailable)
              const DkText(
                'The widget inspector, oversized images, repaint rainbow and '
                'layout bounds need a debug build.',
                color: DkTextColor.tertiary,
                style: DkTextStyle.caption,
              ),
          ],
        ),
      ),
    );
  }

  Widget _onOffSection(
    String title,
    IconData icon,
    bool isOn,
    ValueChanged<bool> onChanged,
  ) => _section(
    title,
    icon,
    DebugChoiceChips<bool>(
      choices: _offOn,
      selectedChoice: isOn,
      labelOf: (value) => value ? 'On' : 'Off',
      onSelected: onChanged,
    ),
  );

  Widget _section(String title, IconData icon, Widget child) => Padding(
    padding: EdgeInsetsDirectional.only(bottom: DkSpacing.space3),
    child: DebugSectionCard(
      title: title,
      icon: icon,
      iconColor: DkColors.info,
      child: child,
    ),
  );
}
