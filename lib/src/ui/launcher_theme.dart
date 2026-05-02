import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class LauncherTheme {
  // Brand Colors
  static const Color primary = Color(0xff2379c8);
  static const Color secondary = Color(0xffffdd1f);
  static const Color secondaryHover = Color(0xffffe75f);
  static const Color secondaryActive = Color(0xffffd000);

  // Text Colors
  static const Color textPrimary = Color(0xff313233);
  static const Color textSecondary = Color(0xff7f7f7f);
  static const Color textWhite = Colors.white;
  static const Color textLight = Color(0xff868686);

  // Background Colors
  static const Color bgSurface = Color(0xfff7f9fc);
  static const Color bgCard = Color(0xfff8f8f8);
  static const Color bgDarkPanel = Color(0x80000000);
  static const Color bgGlass = Color(0xE0FFFFFF);

  // Others
  static const Color error = Color(0xffe84a4a);

  // Animation Durations
  static const Duration durationFast = Duration(milliseconds: 150);
  static const Duration durationNormal = Duration(milliseconds: 250);
  static const Duration durationSlow = Duration(milliseconds: 350);

  static ThemeData get themeData {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff2f87d8),
        primary: primary,
        secondary: secondary,
        surface: bgSurface,
      ),
      textTheme: GoogleFonts.notoSansScTextTheme().copyWith(
        displayLarge: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        displayMedium: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        displaySmall: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        headlineLarge: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        headlineMedium: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        headlineSmall: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        titleLarge: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        titleMedium: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        titleSmall: GoogleFonts.notoSansSc(fontWeight: FontWeight.w600),
        bodyLarge: GoogleFonts.notoSansSc(fontWeight: FontWeight.w400),
        bodyMedium: GoogleFonts.notoSansSc(fontWeight: FontWeight.w400),
        bodySmall: GoogleFonts.notoSansSc(fontWeight: FontWeight.w400),
        labelLarge: GoogleFonts.notoSansSc(fontWeight: FontWeight.w500),
        labelMedium: GoogleFonts.notoSansSc(fontWeight: FontWeight.w500),
        labelSmall: GoogleFonts.notoSansSc(fontWeight: FontWeight.w500),
      ),
    );
  }

  static TextStyle get textNum {
    return GoogleFonts.inter();
  }
}
