import 'package:flutter/material.dart';

class KColors {
  static const peach = Color(0xFFF6B39A);
  static const coral = Color(0xFFE8826A);
  static const cream = Color(0xFFFFF7F1);
  static const mint = Color(0xFF8FD3B6);
  static const sky = Color(0xFF8EC3EE);
  static const lavender = Color(0xFFBBA7E0);
  static const sun = Color(0xFFFFCF70);
  static const green = Color(0xFF5DBB8A);
  static const yellow = Color(0xFFF2C14E);
  static const orange = Color(0xFFEE8E4A);
}

bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;

Color cardBg(BuildContext c) =>
    isDark(c) ? const Color(0xFF2A2430) : Colors.white;

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: KColors.coral, brightness: b);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF1C181B) : KColors.cream,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: scheme.onSurface,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF26212A) : Colors.white,
      indicatorColor: scheme.primaryContainer,
      height: 70,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF2B2530) : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
