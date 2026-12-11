// theme.dart - SmartAttend brand colours + Material 3 theme (Orange / White / Dark Grey)
import 'package:flutter/material.dart';

const kOrange = Color(0xFFF97316);
const kOrangeDark = Color(0xFFEA6C0A);
const kOrangeSoft = Color(0x26F97316); // 15% orange
const kOrangeBg = Color(0xFFFFF7ED);
const kDark = Color(0xFF1E1E2E);
const kDark2 = Color(0xFF2A2A3E);
const kBg = Color(0xFFF9FAFB);
const kGreen = Color(0xFF22C55E);
const kRed = Color(0xFFEF4444);
const kAmber = Color(0xFFF59E0B);
const kGrey = Color(0xFF6B7280);
const kBorder = Color(0xFFE5E7EB);

const kGradient = LinearGradient(
  colors: [Color(0xFFF97316), Color(0xFFC2410C)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kOrange, primary: kOrange, brightness: Brightness.light)
      .copyWith(surfaceTint: Colors.transparent, surfaceContainerLow: Colors.white);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBg,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kOrange, foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kOrange, side: const BorderSide(color: kOrange),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true, fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kOrange, width: 1.6)),
    ),
  );
}
