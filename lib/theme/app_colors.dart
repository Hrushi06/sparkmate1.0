import 'package:flutter/material.dart';

/// Centralized color tokens for SparkMate.
/// Every screen imports from here instead of hardcoding colors.
class AppColors {
  AppColors._(); // prevent instantiation

  // ───────────────────────────── Brand ─────────────────────────────
  // Monochrome: black ink on soft grey, charcoal accents, white on night.
  static const Color primary = Color(0xFF1A1A1A);        // near-black
  static const Color primaryLight = Color(0xFFEBEBEB);   // light grey tint
  static const Color primaryDark = Color(0xFF000000);    // black
  static const Color primarySoft = Color(0xFFA6A6A6);    // mid grey
  static const Color secondary = Color(0xFF4F5257);      // slate grey
  static const Color secondaryLight = Color(0xFFE4E5E7); // slate tint

  static const Color ink = Color(0xFF111111);            // primary CTA / text
  static const Color paper = Color(0xFFF4F4F4);          // page background
  static const Color sand = Color(0xFFE6E6E6);           // image placeholder

  // ───────────────────────────── Gradients ─────────────────────────
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFF3A3A3A), Color(0xFF0D0D0D)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient premiumGradient = LinearGradient(
    colors: [Color(0xFFEBCB86), Color(0xFFC99A4A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient premiumDarkGradient = LinearGradient(
    colors: [Color(0xFF262626), Color(0xFF0B0B0B)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  // ───────────────────────────── Semantic ──────────────────────────
  static const Color gold = Color(0xFFD9A441);
  static const Color goldBright = Color(0xFFEBCB86);
  static const Color success = Color(0xFF3F8F5A);
  static const Color error = Color(0xFFD03B3B);
  static const Color superLike = Color(0xFF4F5257); // slate
  static const Color warning = Color(0xFFB7892F);
  static const Color verified = Color(0xFF7A7F88);  // cool grey check

  // ───────────────────────────── Light Mode ────────────────────────
  static const Color lightBackground = Color(0xFFF4F4F4);     // soft grey
  static const Color lightSurface = Color(0xFFFFFFFF);         // card
  static const Color lightSurfaceAlt = Color(0xFFE9E9E9);      // raised grey
  static const Color lightTextPrimary = Color(0xFF111111);     // ink
  static const Color lightTextSecondary = Color(0xFF5E5E5E);
  static const Color lightTextTertiary = Color(0xFF8C8C8C);
  static const Color lightDivider = Color(0xFFE2E2E2);         // hairline
  static const Color lightInputFill = Color(0xFFFFFFFF);
  static const Color lightInputBorder = Color(0xFFE2E2E2);

  // ───────────────────────────── Dark Mode ─────────────────────────
  static const Color darkBackground = Color(0xFF0C0C0C);       // black
  static const Color darkSurface = Color(0xFF171717);          // card
  static const Color darkSurfaceAlt = Color(0xFF232323);       // raised
  static const Color darkTextPrimary = Color(0xFFF2F2F2);      // white
  static const Color darkTextSecondary = Color(0xFFADADAD);
  static const Color darkTextTertiary = Color(0xFF777777);
  static const Color darkDivider = Color(0xFF2B2B2B);
  static const Color darkInputFill = Color(0xFF171717);
  static const Color darkInputBorder = Color(0xFF2B2B2B);
  static const Color darkPrimary = Color(0xFFE6E6E6);          // light grey accent
  static const Color darkPrimaryLight = Color(0xFF262626);     // grey tint

  // ───────────────────────────── Helpers ───────────────────────────
  /// Get the correct background color for the current theme
  static Color background(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBackground
          : lightBackground;

  /// Get the correct surface color for the current theme
  static Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurface
          : lightSurface;

  /// Get the correct alt surface color
  static Color surfaceAlt(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurfaceAlt
          : lightSurfaceAlt;

  /// Get the correct primary text color
  static Color textPrimary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextPrimary
          : lightTextPrimary;

  /// Get the correct secondary text color
  static Color textSecondary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextSecondary
          : lightTextSecondary;

  /// Get the correct tertiary text color
  static Color textTertiary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextTertiary
          : lightTextTertiary;

  /// Get the correct divider color
  static Color divider(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkDivider
          : lightDivider;

  /// Get the correct input fill color
  static Color inputFill(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkInputFill
          : lightInputFill;

  /// Get the correct input border color
  static Color inputBorder(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkInputBorder
          : lightInputBorder;

  /// Get the theme-aware primary color
  static Color themePrimary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkPrimary
          : primary;

  /// Text/icon color on top of [themePrimary]: white in light mode,
  /// near-black in dark mode (where the accent is light grey).
  static Color onThemePrimary(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBackground
          : Colors.white;

  /// Get the theme-aware primary light color
  static Color themePrimaryLight(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkPrimaryLight
          : primaryLight;

  /// Primary call-to-action fill: black on grey (light), white on black (dark).
  static Color cta(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkTextPrimary
          : ink;

  /// Text/icon color that sits on top of [cta].
  static Color onCta(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkBackground
          : paper;
}
