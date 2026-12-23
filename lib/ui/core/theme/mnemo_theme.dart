import 'package:flutter/material.dart';

/// Clean, modern dark-studio design tokens (inspired by Linear / Raycast / Notion Dark).
class MnemoColors {
  static const Color deepNavy = Color(0xFF06070F);
  static const Color midnightBlue = Color(0xFF0E1020);
  static const Color darkPurple = Color(0xFF15152A);
  static const Color windowBg = Color(0xAD0C0E1C);
  static const Color windowHeaderBg = Color(0xCC10132A);
  static const Color glassBorder = Color(0x407C8CFF);
  static const Color glassBorderActive = Color(0xFF4F8CFF);

  static const Color electricBlue = Color(0xFF4F8CFF);
  static const Color cyan = Color(0xFF38BDF8);
  static const Color turquoise = Color(0xFF22E6C3);
  static const Color purple = Color(0xFFB45CFF);
  static const Color violet = Color(0xFF6D28D9);
  static const Color emerald = Color(0xFF10B981);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFF43F5E);

  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [
      electricBlue,
      purple,
    ],
  );

  static const LinearGradient chatReplyGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF1C2438),
      Color(0xFF182032),
    ],
  );

  static const LinearGradient flashcardFrontGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF192236),
      Color(0xFF151C2C),
    ],
  );
}

class MnemoTheme {
  static ThemeData dark() {
    const colorScheme = ColorScheme.dark(
      primary: MnemoColors.electricBlue,
      secondary: MnemoColors.turquoise,
      tertiary: MnemoColors.purple,
      surface: MnemoColors.midnightBlue,
      error: MnemoColors.rose,
      onPrimary: Colors.white,
      onSecondary: MnemoColors.deepNavy,
      onSurface: MnemoColors.textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: MnemoColors.deepNavy,
      fontFamily: 'Segoe UI',
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 21,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: MnemoColors.textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: MnemoColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 13.5,
          height: 1.5,
          color: MnemoColors.textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12,
          height: 1.4,
          color: MnemoColors.textSecondary,
        ),
        labelSmall: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.3,
          color: MnemoColors.textSecondary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xCC090B17),
        hintStyle: const TextStyle(color: MnemoColors.textMuted, fontSize: 13.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: MnemoColors.glassBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: MnemoColors.glassBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: MnemoColors.electricBlue, width: 1.3),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: MnemoColors.midnightBlue,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: MnemoColors.glassBorder),
        ),
        textStyle: const TextStyle(color: MnemoColors.textPrimary, fontSize: 12),
      ),
    );
  }
}
