import 'package:devscope/src/performance/weak_device/debug_weak_device.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_choice_chips.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Runs the app as an old phone would ([DebugWeakDevice]).
class DebugWeakDeviceScreen extends StatefulWidget {
  const DebugWeakDeviceScreen({super.key, this.weakDevice});

  /// [DebugWeakDevice.instance] when null.
  final DebugWeakDevice? weakDevice;

  @override
  State<DebugWeakDeviceScreen> createState() => _DebugWeakDeviceScreenState();
}

class _DebugWeakDeviceScreenState extends State<DebugWeakDeviceScreen>
    with DebugDarkModeWhileOpen {
  void sendMemoryWarning() {
    WidgetsBinding.instance.handleMemoryPressure();
    DkToast.showSuccess(context, 'Low memory warning sent');
  }

  @override
  Widget build(BuildContext context) {
    final weakDevice = widget.weakDevice ?? DebugWeakDevice.instance;
    return ListenableBuilder(
      listenable: weakDevice,
      builder: (context, _) => DkPanelPage(
        title: const DkText('Weak device', style: DkTextStyle.titleLg),
        actions: [
          DkIconButton.sm(
            icon: Icons.restart_alt,
            tooltip: 'Turn everything off',
            iconColor: DkColors.white,
            onPressed: weakDevice.isActive ? weakDevice.reset : null,
          ),
        ],
        body: ListView(
          padding: DkSpacing.space4.allInsets,
          children: [
            const DkText(
              'Runs the app as an old phone would, when the panel closes. '
              'Then look at the slow frames in Performance.',
              style: DkTextStyle.caption,
            ),
            DkSpacing.verticalSpaceMd,
            _Section(
              title: 'Speed',
              icon: Icons.slow_motion_video,
              hint:
                  'Slows down what Flutter does in each frame. Not the GPU, '
                  'nor the code between two frames, nor the network: Network '
                  'chaos does that. A debug build is slow already.',
              child: DebugChoiceChips<int>(
                choices: DebugWeakDevice.slowdownChoices,
                selectedChoice: weakDevice.slowdown,
                labelOf: (slowdown) =>
                    slowdown == 1 ? 'Device' : '${slowdown}x slower',
                onSelected: weakDevice.setSlowdown,
              ),
            ),
            DkSpacing.verticalSpaceMd,
            _Section(
              title: 'Little memory for images (25 MB)',
              icon: Icons.photo_library_outlined,
              hint:
                  'Images leave the memory sooner, and load again when they '
                  'are back on screen.',
              child: DebugChoiceChips<bool>(
                choices: const [false, true],
                selectedChoice: weakDevice.hasLittleImageMemory,
                labelOf: (isLittle) => isLittle ? 'On' : 'Off',
                onSelected: weakDevice.setLittleImageMemory,
              ),
            ),
            DkSpacing.verticalSpaceMd,
            _Section(
              title: 'Low memory warning',
              icon: Icons.memory,
              hint:
                  'What the system sends when memory runs out: Flutter clears '
                  "its images, and the app's didHaveMemoryPressure runs.",
              child: DkButton.secondary(
                text: 'Send it now',
                isFullWidth: true,
                onPressed: sendMemoryWarning,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.hint,
    required this.child,
  });

  final String title;
  final IconData icon;
  final String hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DebugSectionCard(
      title: title,
      icon: icon,
      iconColor: DkColors.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          child,
          DkSpacing.verticalSpaceSm,
          DkText(hint, color: DkTextColor.tertiary, style: DkTextStyle.caption),
        ],
      ),
    );
  }
}
