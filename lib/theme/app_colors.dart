import 'package:flutter/material.dart';

/// Centralized color tokens for SparkMate.
/// Every screen imports from here instead of hardcoding colors.
class AppColors {
  AppColors._(); // prevent instantiation

  // ───────────────────────────── Brand ─────────────────────────────
  // "Editorial Warmth": warm paper, ink, and a single coral accent.
  static const Color primary = Color(0xFFE4583E);        // coral
  static const Color primaryLight = Color(0xFFFBE3DC);   // coral tint
  static const Color primaryDark = Color(0xFFB8432C);    // deep coral
  static const Color primarySoft = Color(0xFFF2A897);    // soft coral
  static const Color secondary = Color(0xFF5E6B3C);      // olive
  static const Color secondaryLight = Color(0xFFE9EDDD); // olive tint

  static const Color ink = Color(0xFF1C1915);            // primary CTA / text
  static const Color paper = Color(0xFFF5F0E8);          // page background
  static const Color sand = Color(0xFFECE4D7);           // image placeholder

  // ───────────────────────────── Gradients ─────────────────────────
  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFFE96A4F), Color(0xFFD24A31)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient premiumGradient = LinearGradient(
    colors: [Color(0xFFEBCB86), Color(0xFFC99A4A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient premiumDarkGradient = LinearGradient(
    colors: [Color(0xFF2B2620), Color(0xFF15120F)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  // ───────────────────────────── Semantic ──────────────────────────
  static const Color gold = Color(0xFFD9A441);
  static const Color goldBright = Color(0xFFEBCB86);
  static const Color success = Color(0xFF4F8A5B);
  static const Color error = Color(0xFFC8412E);
  static const Color superLike = Color(0xFF5E6B3C); // olive
  static const Color warning = Color(0xFFD08A2E);
  static const Color verified = Color(0xFF5E6B3C);  // olive

  // ───────────────────────────── Light Mode ────────────────────────
  static const Color lightBackground = Color(0xFFF5F0E8);     // warm paper
  static const Color lightSurface = Color(0xFFFFFDF9);         // card
  static const Color lightSurfaceAlt = Color(0xFFECE4D7);      // sand
  static const Color lightTextPrimary = Color(0xFF1C1915);     // ink
  static const Color lightTextSecondary = Color(0xFF6B6358);   // warm grey
  static const Color lightTextTertiary = Color(0xFF948B7E);    // muted
  static const Color lightDivider = Color(0xFFE6DED1);         // hairline
  static const Color lightInputFill = Color(0xFFFFFDF9);
  static const Color lightInputBorder = Color(0xFFE6DED1);

  // ───────────────────────────── Dark Mode ─────────────────────────
  static const Color darkBackground = Color(0xFF15120F);       // night paper
  static const Color darkSurface = Color(0xFF1F1B17);          // card
  static const Color darkSurfaceAlt = Color(0xFF2A251F);       // raised
  static const Color darkTextPrimary = Color(0xFFF2EBDF);      // cream
  static const Color darkTextSecondary = Color(0xFFB5AB9C);
  static const Color darkTextTertiary = Color(0xFF81786B);
  static const Color darkDivider = Color(0xFF342E27);
  static const Color darkInputFill = Color(0xFF1F1B17);
  static const Color darkInputBorder = Color(0xFF342E27);
  static const Color darkPrimary = Color(0xFFEE6A50);          // brighter coral
  static const Color darkPrimaryLight = Color(0xFF3A231C);     // coral tint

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

  /// Get the theme-aware primary light color
  static Color themePrimaryLight(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkPrimaryLight
          : primaryLight;

  /// Primary call-to-action fill: ink on paper (light), cream on night (dark).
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
