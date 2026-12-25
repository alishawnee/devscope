/// A color vision the debug panel simulates over the whole app.
enum DebugColorVision {
  normal,
  protanopia,
  deuteranopia,
  tritanopia,
  grayscale;

  String get label => switch (this) {
    normal => 'Normal',
    protanopia => 'Protanopia',
    deuteranopia => 'Deuteranopia',
    tritanopia => 'Tritanopia',
    grayscale => 'Grayscale',
  };

  /// The 4 × 5 color matrix that simulates it, or null for normal vision.
  /// The dichromacy matrices are the common simulation set (red-, green-
  /// and blue-blind); grayscale uses the Rec. 709 luminance weights.
  List<double>? get colorMatrix => switch (this) {
    normal => null,
    protanopia => const [
      0.567, 0.433, 0, 0, 0, //
      0.558, 0.442, 0, 0, 0, //
      0, 0.242, 0.758, 0, 0, //
      0, 0, 0, 1, 0,
    ],
    deuteranopia => const [
      0.625, 0.375, 0, 0, 0, //
      0.7, 0.3, 0, 0, 0, //
      0, 0.3, 0.7, 0, 0, //
      0, 0, 0, 1, 0,
    ],
    tritanopia => const [
      0.95, 0.05, 0, 0, 0, //
      0, 0.433, 0.567, 0, 0, //
      0, 0.475, 0.525, 0, 0, //
      0, 0, 0, 1, 0,
    ],
    grayscale => const [
      0.2126, 0.7152, 0.0722, 0, 0, //
      0.2126, 0.7152, 0.0722, 0, 0, //
      0.2126, 0.7152, 0.0722, 0, 0, //
      0, 0, 0, 1, 0,
    ],
  };
}
