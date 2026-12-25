import 'package:devscope/src/config/debug_kit_runtime.dart';
import 'package:devscope/src/kit/debug_panel_snapshot.dart';
import 'package:devscope/src/navigation/debug_route_location.dart';
import 'package:devscope/src/redaction/sensitive_data_redactor.dart';
import 'package:devscope/src/ui/debug_dark_mode_while_open.dart';
import 'package:devscope/src/ui/dk_ui.dart';
import 'package:devscope/src/ui/widgets/debug_key_value_block.dart';
import 'package:devscope/src/ui/widgets/debug_section_card.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The app's route stack (masked, from `DevScopeConfig.routeStack`), the
/// screen the panel was opened from, and a field that opens any in-app
/// location through `DevScopeConfig.openLocation`.
class DebugNavigationScreen extends StatefulWidget {
  const DebugNavigationScreen({super.key, this.openLocation});

  /// `DevScopeConfig.openLocation` when null.
  final Future<void> Function(BuildContext context, String location)?
  openLocation;

  @override
  State<DebugNavigationScreen> createState() => _DebugNavigationScreenState();
}

class _DebugNavigationScreenState extends State<DebugNavigationScreen>
    with DebugDarkModeWhileOpen {
  final TextEditingController locationController = TextEditingController();
  String? locationError;

  @override
  void dispose() {
    locationController.dispose();
    super.dispose();
  }

  bool hasRouteStackFailed = false;

  /// The app's route stack; empty when its callback throws, which is logged
  /// once and must not take the screen down.
  List<String> readRouteStack() {
    try {
      final stack = DebugKitRuntime.config.routeStack?.call() ?? const [];
      hasRouteStackFailed = false;
      return stack;
    } catch (error, stackTrace) {
      if (!hasRouteStackFailed) {
        DebugKitRuntime.talker.warning(
          'Debug kit: DevScopeConfig.routeStack failed',
          error,
          stackTrace,
        );
      }
      hasRouteStackFailed = true;
      return const [];
    }
  }

  Future<void> openTypedLocation() async {
    final location = locationController.text.trim();
    final error = validateDebugRouteLocation(location);
    setState(() => locationError = error);
    if (error != null) return;
    final openLocation =
        widget.openLocation ?? DebugKitRuntime.config.openLocation;
    if (openLocation == null) return;
    try {
      await openLocation(context, location);
    } catch (error, stackTrace) {
      DebugKitRuntime.talker.error(
        'Debug navigation: the app could not open the location',
        error,
        stackTrace,
      );
      if (mounted) {
        DkToast.showError(context, 'The app could not open it (see Logs)');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final redactor = SensitiveDataRedactor.standard;
    final locations = readRouteStack();
    final stack = {
      for (final (index, location) in locations.indexed)
        '${index + 1}': redactor.redactText(location),
    };
    final canOpenLocations =
        widget.openLocation != null ||
        DebugKitRuntime.config.openLocation != null;

    return DkPanelPage(
      title: const DkText('Navigation', style: DkTextStyle.titleLg),
      body: ListView(
        padding: DkSpacing.space4.allInsets,
        children: [
          DebugSectionCard(
            title: 'Route stack (bottom first)',
            icon: Icons.layers_outlined,
            iconColor: DkColors.info,
            child: DebugKeyValueBlock(
              entries: {
                'Opened from':
                    DebugPanelSnapshot.latest?.routeLocation ?? 'unknown',
                if (hasRouteStackFailed)
                  'Route stack': 'the app could not give it (see Logs)',
                ...stack,
              },
            ),
          ),
          if (canOpenLocations) ...[
            DkSpacing.verticalSpaceMd,
            DebugSectionCard(
              title: 'Open a location',
              icon: Icons.open_in_new,
              iconColor: DkColors.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DkTextField(
                    controller: locationController,
                    label: 'Location',
                    placeholder: '/home/my-businesses',
                    keyboardType: TextInputType.url,
                    errorText: locationError,
                  ),
                  DkSpacing.verticalSpaceMd,
                  DkButton.primary(
                    text: 'Open',
                    isFullWidth: true,
                    onPressed: openTypedLocation,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
