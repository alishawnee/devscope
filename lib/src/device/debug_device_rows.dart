// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The device rows of a bug report: system, screen, text scale, theme and
/// language. They hold no device identifier.
Map<String, String> debugDeviceRows({
  required MediaQueryData mediaQuery,
  required String operatingSystem,
  required String operatingSystemVersion,
  required Locale appLocale,
  required Brightness appBrightness,
}) {
  final screenSize = mediaQuery.size;
  return {
    'System': '$operatingSystem $operatingSystemVersion',
    'Screen':
        '${screenSize.width.toStringAsFixed(0)} × '
        '${screenSize.height.toStringAsFixed(0)} logical pixels',
    'Pixel ratio': mediaQuery.devicePixelRatio.toStringAsFixed(2),
    'Text scale': mediaQuery.textScaler.scale(1).toStringAsFixed(2),
    'App theme': appBrightness.name,
    'Device theme': mediaQuery.platformBrightness.name,
    'App language': appLocale.toLanguageTag(),
    'Reduced motion': mediaQuery.disableAnimations ? 'on' : 'off',
  };
}
