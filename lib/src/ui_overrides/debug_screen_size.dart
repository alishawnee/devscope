import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// A screen the debug panel lays the app out on, in logical pixels, to see
/// a small phone, a large one or a tablet without the device.
enum DebugScreenSize {
  smallPhone('Small phone', Size(320, 568)),
  phone('Phone', Size(360, 800)),
  largePhone('Large phone', Size(430, 932)),
  phoneOnItsSide('Phone on its side', Size(800, 360)),
  tablet('Tablet', Size(820, 1180)),
  tabletOnItsSide('Tablet on its side', Size(1180, 820));

  const DebugScreenSize(this.label, this.size);

  /// As shown: `Tablet`.
  final String label;
  final Size size;

  /// `820 × 1180`.
  String get dimensions => '${size.width.round()} × ${size.height.round()}';

  /// How much the app is shrunk to show this screen on one of [available]:
  /// 1 when it fits.
  double scaleOn(Size available) => available.isEmpty
      ? 1
      : math.min(
          1,
          math.min(
            available.width / size.width,
            available.height / size.height,
          ),
        );
}
