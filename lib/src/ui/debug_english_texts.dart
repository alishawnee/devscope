// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// [child] with Flutter's texts in English, left to right.
///
/// The app's locale and its own texts stay as they are: its tools
/// (`extraModules`) read them, and the Device tool shows the locale. An app
/// without Material's texts (a `CupertinoApp`, a `WidgetsApp`) gets them
/// here.
///
/// The app's texts are handed on as it loaded them, not loaded again as
/// [Localizations.override] does: texts that come from a file or a server
/// would leave the page empty meanwhile, and for good when that fails.
class DebugEnglishTexts extends StatelessWidget {
  const DebugEnglishTexts({
    super.key,
    this.moreTexts = const [],
    required this.child,
  });

  /// More texts in English, such as another package's widgets need.
  final List<LocalizationsDelegate<Object?>> moreTexts;

  final Widget child;

  static const List<LocalizationsDelegate<Object?>> _flutterTexts = [
    DebugLoadedTexts<MaterialLocalizations>(
      MaterialLocalizations,
      DefaultMaterialLocalizations(),
    ),
    DebugLoadedTexts<CupertinoLocalizations>(
      CupertinoLocalizations,
      DefaultCupertinoLocalizations(),
    ),
    DebugLoadedTexts<WidgetsLocalizations>(
      WidgetsLocalizations,
      DefaultWidgetsLocalizations(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final english = [...moreTexts, ..._flutterTexts];
    final types = {for (final delegate in english) delegate.type};
    final appDelegates =
        context.findAncestorWidgetOfExactType<Localizations>()?.delegates ??
        const [];
    return Localizations(
      // Read from the context: a change of the app's language builds this
      // again, with the texts it loaded for the new one.
      locale: Localizations.maybeLocaleOf(context) ?? const Locale('en'),
      delegates: [
        ...english,
        for (final delegate in appDelegates)
          if (types.add(delegate.type))
            if (Localizations.of<Object>(context, delegate.type)
                case final texts?)
              DebugLoadedTexts<Object>(delegate.type, texts),
      ],
      child: child,
    );
  }
}

/// [texts] of [type], loaded already, for every locale.
///
/// [T] is [type] where that is known: [Localizations] looks for a delegate
/// of `WidgetsLocalizations` by it.
class DebugLoadedTexts<T extends Object> extends LocalizationsDelegate<T> {
  const DebugLoadedTexts(this.type, this.texts);

  @override
  final Type type;

  final T texts;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<T> load(Locale locale) => SynchronousFuture<T>(texts);

  @override
  bool shouldReload(DebugLoadedTexts<T> old) =>
      type != old.type || !identical(texts, old.texts);
}
