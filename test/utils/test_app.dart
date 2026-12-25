// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Wraps a widget under test in a `MaterialApp` (which gives the kit's
/// toasts a `ScaffoldMessenger`).
class TestApp extends StatelessWidget {
  const TestApp({super.key, required this.home, this.locale});

  final Widget home;
  final Locale? locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(locale: locale, home: home);
  }
}
