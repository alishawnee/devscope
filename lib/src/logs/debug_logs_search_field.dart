import 'package:devscope/src/ui/dk_ui.dart';
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Talker's screen ([child]) with its search field made safe to press, and a
/// button that pastes into it.
///
/// The field is Talker's own, and its copy and paste menu fails: Flutter
/// opens the menu on the app's top overlay, where material_ui's texts are
/// not found. So a press on the field only places the cursor and opens the
/// keyboard, whatever its length, and the button does the pasting.
class DebugLogsSearchField extends StatefulWidget {
  const DebugLogsSearchField({super.key, required this.child});

  final Widget child;

  static const Key pasteKey = ValueKey('debug-logs-paste');

  @override
  State<DebugLogsSearchField> createState() => _DebugLogsSearchFieldState();
}

class _DebugLogsSearchFieldState extends State<DebugLogsSearchField> {
  EditableTextState? _lastField;

  /// Talker's search field, or null when it shows none.
  EditableTextState? get _field {
    final lastField = _lastField;
    if (lastField != null && lastField.mounted) return lastField;
    EditableTextState? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is EditableTextState) {
        found = element.state as EditableTextState;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return _lastField = found;
  }

  /// Whether a press that reaches [targets] (the deepest first) is on the
  /// field, its padding or its search icon, and not on its clear button.
  bool _isOnField(List<HitTestTarget> targets) {
    RenderObject? fieldArea;
    _field?.context.visitAncestorElements((element) {
      if (element.widget is! TextSelectionGestureDetector) return true;
      fieldArea = element.renderObject;
      return false;
    });
    final area = fieldArea;
    if (area == null) return false;
    final areaIndex = targets.indexOf(area);
    if (areaIndex == -1) return false;
    final inside = targets.take(areaIndex);
    return inside.any((target) => target is RenderEditable) ||
        !inside.any((target) => target is RenderPointerListener);
  }

  void _placeCursor(TapUpDetails details) {
    final field = _field;
    if (field == null) return;
    // As from the keyboard: a cursor placed by touch gets a handle, which
    // opens the menu too.
    field
      ..userUpdateTextEditingValue(
        field.textEditingValue.copyWith(
          selection: TextSelection.fromPosition(
            field.renderEditable.getPositionForPoint(details.globalPosition),
          ),
        ),
        SelectionChangedCause.keyboard,
      )
      ..requestKeyboard();
  }

  Future<void> _paste() async {
    final ClipboardData? clipboard;
    try {
      clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    } on PlatformException {
      return;
    }
    final text = clipboard?.text?.trim() ?? '';
    if (!mounted || text.isEmpty) return;
    _field?.userUpdateTextEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
      SelectionChangedCause.keyboard,
    );
  }

  /// The room the button takes at the bottom of the list.
  static const double _buttonRoom = kMinInteractiveDimension + DkSpacing.space4;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: _FieldPress(
          isOnField: _isOnField,
          onTapUp: _placeCursor,
          child: _withButtonRoom(context, widget.child),
        ),
      ),
      PositionedDirectional(
        end: DkSpacing.space4,
        // Above the keyboard: the search is typed and pasted together.
        bottom:
            DkSpacing.space4 +
            MediaQuery.paddingOf(context).bottom +
            MediaQuery.viewInsetsOf(context).bottom,
        child: FloatingActionButton.small(
          key: DebugLogsSearchField.pasteKey,
          heroTag: null,
          tooltip: 'Paste into the search',
          backgroundColor: DkColors.gray600,
          foregroundColor: DkColors.white,
          onPressed: _paste,
          child: const Icon(Icons.content_paste_search),
        ),
      ),
    ],
  );

  /// Talker's list ends above the screen's bottom padding: with the button
  /// counted in it, the last line scrolls clear of the button.
  static Widget _withButtonRoom(BuildContext context, Widget child) {
    final mediaQuery = MediaQuery.of(context);
    return MediaQuery(
      data: mediaQuery.copyWith(
        padding: mediaQuery.padding.copyWith(
          bottom: mediaQuery.padding.bottom + _buttonRoom,
        ),
      ),
      child: child,
    );
  }
}

/// Takes the presses on the field for itself, so the field never sees them;
/// every other press goes to [child] as usual.
class _FieldPress extends SingleChildRenderObjectWidget {
  const _FieldPress({
    required this.isOnField,
    required this.onTapUp,
    required super.child,
  });

  final bool Function(List<HitTestTarget> targets) isOnField;
  final GestureTapUpCallback onTapUp;

  @override
  _RenderFieldPress createRenderObject(BuildContext context) =>
      _RenderFieldPress(isOnField, onTapUp);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderFieldPress renderObject,
  ) => renderObject
    ..isOnField = isOnField
    ..onTapUp = onTapUp;
}

class _RenderFieldPress extends RenderProxyBox {
  _RenderFieldPress(this.isOnField, GestureTapUpCallback onTapUp) {
    this.onTapUp = onTapUp;
  }

  bool Function(List<HitTestTarget> targets) isOnField;

  final TapGestureRecognizer _tap = TapGestureRecognizer();

  set onTapUp(GestureTapUpCallback value) => _tap.onTapUp = value;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final childResult = BoxHitTestResult();
    super.hitTest(childResult, position: position);
    if (!isOnField([for (final entry in childResult.path) entry.target])) {
      return super.hitTest(result, position: position);
    }
    result.add(_FieldHit(this, position));
    return true;
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    if (entry is _FieldHit && event is PointerDownEvent) {
      _tap.addPointer(event);
    }
  }

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }
}

class _FieldHit extends BoxHitTestEntry {
  _FieldHit(super.target, super.localPosition);
}
