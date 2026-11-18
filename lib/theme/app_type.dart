import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sparkmate/theme/app_colors.dart';

/// Typography for the "Editorial Warmth" look.
/// Fraunces (serif) for names and headlines, Inter for everything else.
class AppType {
  AppType._();

  /// Serif display style for names, screen titles and prompts.
  static TextStyle serif(
    BuildContext context, {
    double size = 28,
    FontWeight weight = FontWeight.w400,
    bool italic = false,
    Color? color,
    double? height,
  }) {
    return GoogleFonts.fraunces(
      fontSize: size,
      fontWeight: weight,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      color: color ?? AppColors.textPrimary(context),
      letterSpacing: size >= 28 ? -0.6 : -0.2,
      height: height,
    );
  }

  /// Small uppercase label ("NEW MATCHES", "SPARKMATE GOLD").
  static TextStyle eyebrow(BuildContext context, {Color? color}) {
    return GoogleFonts.inter(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.6,
      color: color ?? AppColors.textTertiary(context),
    );
  }

  /// Body sans style.
  static TextStyle sans(
    BuildContext context, {
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double? height,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color ?? AppColors.textPrimary(context),
      height: height,
    );
  }
}
