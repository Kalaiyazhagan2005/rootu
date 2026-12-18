import 'package:flutter/material.dart';

class AppTheme {
  // Refined balanced palette: deep slate-forest + warm alabaster + muted sage + amber accent
  static const Color primaryDark = Color(0xFF1A382E);      // Deep slate-pine
  static const Color primaryMid = Color(0xFF285244);       // Muted forest-slate
  static const Color primaryGreen = Color(0xFF2E6B56);     // Calm emerald-teal
  static const Color mintSurface = Color(0xFFE7EFEA);      // Soft airy mist badge
  static const Color accentAmber = Color(0xFFD98A2B);      // Warm travel amber highlight
  static const Color accentLightGreen = Color(0xFFA7C957); // Convoy active telemetry accent
  static const Color backgroundCream = Color(0xFFF8F8F5);  // Clean warm alabaster
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color inputBorder = Color(0xFFE2E6E3);
  static const Color inputFill = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF16211D);
  static const Color textSecondary = Color(0xFF5D6A64);
  static const Color textHint = Color(0xFF96A19C);
  static const Color errorRed = Color(0xFFD32F2F);
  static const Color convoyDarkBg = Color(0xFF0A1713);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: backgroundCream,
      primaryColor: primaryDark,
      colorScheme: const ColorScheme.light(
        primary: primaryDark,
        secondary: primaryGreen,
        tertiary: accentAmber,
        surface: cardWhite,
        error: errorRed,
        onPrimary: Colors.white,
        onSurface: textPrimary,
      ),
      fontFamily: 'Inter',
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: primaryDark),
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryDark,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryDark,
          side: const BorderSide(color: inputBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
      ),
    );
  }
}
