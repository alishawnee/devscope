import 'package:devscope/src/qa/debug_qa_build.dart';
import 'package:devscope/src/ui_overrides/debug_color_vision.dart';
import 'package:devscope/src/ui_overrides/debug_screen_size.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// How the debug panel changes the app's look for testing: text scale, screen
/// size, direction, color vision, the layout grid, the performance overlay,
/// layout bounds, slow animations, the widget inspector, shown taps, the tap
/// target audit, cut-off texts, the screen reader view, oversized images and
/// repaint rainbow. In memory only.
///
/// One per app, like the network chaos, because `DebugUiOverridesScope`
/// sits above the screens it changes. Screens take it as an optional
/// parameter (tests pass their own).
class DebugUiOverrides extends ChangeNotifier {
  DebugUiOverrides({VoidCallback? repaintEverything})
    : _repaintEverything = repaintEverything ?? _reassembleApplication;

  static final DebugUiOverrides instance = DebugUiOverrides();

  /// The text scales offered, up to twice the default.
  static const List<double?> textScaleChoices = [null, 1.3, 1.6, 2];

  /// How much slower animations run while slowed down.
  static const double slowAnimationFactor = 5;

  final VoidCallback _repaintEverything;

  double? _textScale;
  DebugScreenSize? _screenSize;
  TextDirection? _forcedDirection;
  DebugColorVision _colorVision = DebugColorVision.normal;
  bool _isGridShown = false;
  bool _isPerformanceOverlayShown = false;
  bool _areLayoutBoundsShown = false;
  bool _areAnimationsSlow = false;
  bool _isInspectorOn = false;
  bool _areTouchesShown = false;
  bool _isTapTargetAuditShown = false;
  bool _isCutTextShown = false;
  bool _isScreenReaderViewShown = false;
  bool _areOversizedImagesShown = false;
  bool _areRepaintsShown = false;

  /// null keeps the device's text scale.
  double? get textScale => _textScale;

  /// The screen the app is laid out on; null keeps the device's. Not while
  /// the panel is open, which stays readable.
  DebugScreenSize? get screenSize => _screenSize;

  /// null keeps the language's direction.
  TextDirection? get forcedDirection => _forcedDirection;
  DebugColorVision get colorVision => _colorVision;
  bool get isGridShown => _isGridShown;
  bool get isPerformanceOverlayShown => _isPerformanceOverlayShown;
  bool get areLayoutBoundsShown => _areLayoutBoundsShown;
  bool get areAnimationsSlow => _areAnimationsSlow;

  /// A tap shows the tapped widget's type, size, constraints, padding and
  /// text style, instead of reaching the app.
  bool get isInspectorOn => _isInspectorOn;

  /// Each finger shows as a circle, for screen recordings of a bug.
  bool get areTouchesShown => _areTouchesShown;

  /// Tappable areas smaller than [minimumTapTarget] are outlined in red.
  bool get isTapTargetAuditShown => _isTapTargetAuditShown;

  /// Texts that do not show whole are outlined.
  bool get isCutTextShown => _isCutTextShown;

  /// Flutter's `SemanticsDebugger`: what a screen reader announces.
  bool get isScreenReaderViewShown => _isScreenReaderViewShown;

  /// Images decoded much larger than shown are drawn inverted
  /// (`debugInvertOversizedImages`).
  bool get areOversizedImagesShown => _areOversizedImagesShown;

  /// Each repaint tints its layer another color (`debugRepaintRainbowEnabled`).
  bool get areRepaintsShown => _areRepaintsShown;

  /// The smallest tap target Android and Flutter recommend, in logical pixels.
  static const double minimumTapTarget = 48;

  bool get isActive =>
      _textScale != null ||
      _screenSize != null ||
      _forcedDirection != null ||
      _colorVision != DebugColorVision.normal ||
      _isGridShown ||
      _isPerformanceOverlayShown ||
      _areLayoutBoundsShown ||
      _areAnimationsSlow ||
      _isInspectorOn ||
      _areTouchesShown ||
      _isTapTargetAuditShown ||
      _isCutTextShown ||
      _isScreenReaderViewShown ||
      _areOversizedImagesShown ||
      _areRepaintsShown;

  void setTextScale(double? textScale) {
    _textScale = textScale;
    notifyListeners();
  }

  void setScreenSize(DebugScreenSize? screenSize) {
    _screenSize = screenSize;
    notifyListeners();
  }

  void setForcedDirection(TextDirection? direction) {
    _forcedDirection = direction;
    notifyListeners();
  }

  void setColorVision(DebugColorVision colorVision) {
    _colorVision = colorVision;
    notifyListeners();
  }

  void setGridShown(bool isShown) {
    _isGridShown = isShown;
    notifyListeners();
  }

  void setPerformanceOverlayShown(bool isShown) {
    _isPerformanceOverlayShown = isShown;
    notifyListeners();
  }

  /// Whether the widget inspector, layout bounds, repaint rainbow and
  /// oversized images work: Flutter compiles what they need into debug
  /// builds only, so in a QA build they stay off.
  static bool get areDebugBuildToolsAvailable => !DebugQaBuild.isQaBuild;

  /// Flutter's own layout-bounds painting (`debugPaintSizeEnabled`). Stays
  /// off without [areDebugBuildToolsAvailable].
  void setLayoutBoundsShown(bool isShown) {
    if (isShown && !areDebugBuildToolsAvailable) return;
    _areLayoutBoundsShown = isShown;
    debugPaintSizeEnabled = isShown;
    _repaintEverything();
    notifyListeners();
  }

  /// Every animation runs [slowAnimationFactor] times slower (`timeDilation`).
  void setAnimationsSlow(bool isSlow) {
    _areAnimationsSlow = isSlow;
    timeDilation = isSlow ? slowAnimationFactor : 1;
    notifyListeners();
  }

  void setInspectorOn(bool isOn) {
    if (isOn && !areDebugBuildToolsAvailable) return;
    _isInspectorOn = isOn;
    notifyListeners();
  }

  void setTouchesShown(bool isShown) {
    _areTouchesShown = isShown;
    notifyListeners();
  }

  void setTapTargetAuditShown(bool isShown) {
    _isTapTargetAuditShown = isShown;
    notifyListeners();
  }

  void setCutTextShown(bool isShown) {
    _isCutTextShown = isShown;
    notifyListeners();
  }

  void setScreenReaderViewShown(bool isShown) {
    _isScreenReaderViewShown = isShown;
    notifyListeners();
  }

  void setOversizedImagesShown(bool isShown) {
    if (isShown && !areDebugBuildToolsAvailable) return;
    _areOversizedImagesShown = isShown;
    debugInvertOversizedImages = isShown;
    _repaintEverything();
    notifyListeners();
  }

  void setRepaintsShown(bool isShown) {
    if (isShown && !areDebugBuildToolsAvailable) return;
    _areRepaintsShown = isShown;
    debugRepaintRainbowEnabled = isShown;
    _repaintEverything();
    notifyListeners();
  }

  /// Turns every override off, with one notification and at most one
  /// repaint of the app (when a painting override was on).
  void reset() {
    final needsRepaint =
        _areLayoutBoundsShown || _areOversizedImagesShown || _areRepaintsShown;
    if (_areLayoutBoundsShown) debugPaintSizeEnabled = false;
    if (_areAnimationsSlow) timeDilation = 1;
    if (_areOversizedImagesShown) debugInvertOversizedImages = false;
    if (_areRepaintsShown) debugRepaintRainbowEnabled = false;
    _areLayoutBoundsShown = false;
    _areAnimationsSlow = false;
    _areOversizedImagesShown = false;
    _areRepaintsShown = false;
    _isInspectorOn = false;
    _areTouchesShown = false;
    _isTapTargetAuditShown = false;
    _isCutTextShown = false;
    _isScreenReaderViewShown = false;
    _textScale = null;
    _screenSize = null;
    _forcedDirection = null;
    _colorVision = DebugColorVision.normal;
    _isGridShown = false;
    _isPerformanceOverlayShown = false;
    if (needsRepaint) _repaintEverything();
    notifyListeners();
  }

  static void _reassembleApplication() {
    WidgetsBinding.instance.reassembleApplication();
  }
}
