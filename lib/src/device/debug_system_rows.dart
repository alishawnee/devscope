import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

/// The permissions the app asks for, in the debug Device screen's order.
const Map<String, Permission> debugDefaultPermissions = {
  'Camera': Permission.camera,
  'Location (in use)': Permission.locationWhenInUse,
  'Contacts': Permission.contacts,
  'Microphone': Permission.microphone,
  'Notifications': Permission.notification,
};

/// The system rows: the platform, the processors and the languages.
Map<String, String> debugSystemRows({
  required String operatingSystem,
  required String operatingSystemVersion,
  required int? processorCount,
  required String platformLocale,
  required String dartVersion,
}) {
  return {
    'System': operatingSystem,
    'Version': operatingSystemVersion,
    'Processors': processorCount == null ? 'unknown' : '$processorCount',
    'Device language': platformLocale,
    'Dart': dartVersion.split(' ').first,
  };
}

/// The screen rows beyond the bug report's: the safe area, the keyboard and
/// the accessibility settings.
Map<String, String> debugScreenDetailRows(MediaQueryData mediaQuery) {
  String insetsLabel(EdgeInsets insets) =>
      'top ${insets.top.toStringAsFixed(0)}, '
      'bottom ${insets.bottom.toStringAsFixed(0)}, '
      'left ${insets.left.toStringAsFixed(0)}, '
      'right ${insets.right.toStringAsFixed(0)}';
  String onOff(bool isOn) => isOn ? 'on' : 'off';
  return {
    'Safe area': insetsLabel(mediaQuery.padding),
    'Keyboard': insetsLabel(mediaQuery.viewInsets),
    'Bold text': onOff(mediaQuery.boldText),
    'High contrast': onOff(mediaQuery.highContrast),
    'Screen reader': onOff(mediaQuery.accessibleNavigation),
  };
}

/// [status] as the Device screen shows it.
///
/// A status a later permission_handler adds shows by its name: a map, not
/// an exhaustive switch, so a new value never fails the app's build.
String debugPermissionLabel(PermissionStatus status) =>
    _permissionLabels[status] ?? status.name;

const Map<PermissionStatus, String> _permissionLabels = {
  PermissionStatus.granted: 'granted',
  PermissionStatus.limited: 'limited',
  PermissionStatus.provisional: 'provisional',
  PermissionStatus.denied: 'not asked or denied',
  PermissionStatus.permanentlyDenied: 'denied for good (settings only)',
  PermissionStatus.restricted: 'restricted',
};
