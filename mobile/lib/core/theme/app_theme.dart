import 'package:flutter/material.dart';

class AppTheme {
  // RootU Brand Color Palette aligned with uploaded UI designs
  static const Color primaryDark = Color(0xFF0E4226);      // Deep forest pine green
  static const Color primaryMid = Color(0xFF1A5D38);       // Mid pine green
  static const Color primaryGreen = Color(0xFF237043);     // Active accent green
  static const Color mintSurface = Color(0xFFE1F0E6);      // Soft mint badge / banner tint
  static const Color accentLightGreen = Color(0xFFA7C957); // Bright convoy badge green
  static const Color backgroundCream = Color(0xFFF6F8F3);  // Warm off-white canvas
  static const Color cardWhite = Color(0xFFFFFFFF);
  static const Color inputBorder = Color(0xFFDDE5DD);
  static const Color inputFill = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF102A1C);
  static const Color textSecondary = Color(0xFF5A6B60);
  static const Color textHint = Color(0xFF94A399);
  static const Color errorRed = Color(0xFFD32F2F);
  static const Color convoyDarkBg = Color(0xFF071B12);

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: backgroundCream,
      primaryColor: primaryDark,
      colorScheme: const ColorScheme.light(
        primary: primaryDark,
        secondary: primaryGreen,
        tertiary: accentLightGreen,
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
