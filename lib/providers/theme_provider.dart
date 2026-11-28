import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sparkmate/theme/app_colors.dart';

class ThemeProvider extends ChangeNotifier {
  static const _key = 'dark_mode';
  bool _isDarkMode = false;

  bool get isDarkMode => _isDarkMode;
  ThemeMode get themeMode => _isDarkMode ? ThemeMode.dark : ThemeMode.light;

  ThemeProvider() {
    _loadFromPrefs();
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool(_key) ?? false;
    notifyListeners();
  }

  Future<void> toggleTheme() async {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, _isDarkMode);
  }

  static ThemeData get lightTheme => _build(Brightness.light);
  static ThemeData get darkTheme => _build(Brightness.dark);

  // ═══════════════════ Monochrome theme ═══════════════════
  // Soft grey / black backgrounds, black and white accents.
  // Fraunces (serif) for headlines, Inter for UI text.
  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;

    final bg = dark ? AppColors.darkBackground : AppColors.lightBackground;
    final surface = dark ? AppColors.darkSurface : AppColors.lightSurface;
    final surfaceAlt = dark ? AppColors.darkSurfaceAlt : AppColors.lightSurfaceAlt;
    final text1 = dark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final text2 = dark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;
    final text3 = dark ? AppColors.darkTextTertiary : AppColors.lightTextTertiary;
    final divider = dark ? AppColors.darkDivider : AppColors.lightDivider;
    final accent = dark ? AppColors.darkPrimary : AppColors.primary;
    final accentSoft = dark ? AppColors.darkPrimaryLight : AppColors.primaryLight;
    final cta = dark ? AppColors.darkTextPrimary : AppColors.ink;
    final onCta = dark ? AppColors.darkBackground : AppColors.paper;

    final textTheme = TextTheme(
      displayLarge: GoogleFonts.fraunces(
          fontSize: 34, fontWeight: FontWeight.w400, color: text1, letterSpacing: -0.8),
      displayMedium: GoogleFonts.fraunces(
          fontSize: 30, fontWeight: FontWeight.w400, color: text1, letterSpacing: -0.6),
      headlineLarge: GoogleFonts.fraunces(
          fontSize: 28, fontWeight: FontWeight.w400, color: text1, letterSpacing: -0.5),
      headlineMedium: GoogleFonts.fraunces(
          fontSize: 24, fontWeight: FontWeight.w400, color: text1, letterSpacing: -0.4),
      headlineSmall: GoogleFonts.fraunces(
          fontSize: 21, fontWeight: FontWeight.w500, color: text1),
      titleLarge: GoogleFonts.inter(
          fontSize: 18, fontWeight: FontWeight.w600, color: text1),
      titleMedium: GoogleFonts.inter(
          fontSize: 16, fontWeight: FontWeight.w500, color: text1),
      titleSmall: GoogleFonts.inter(
          fontSize: 14, fontWeight: FontWeight.w600, color: text1),
      bodyLarge: GoogleFonts.inter(
          fontSize: 15, fontWeight: FontWeight.w400, color: text1, height: 1.5),
      bodyMedium: GoogleFonts.inter(
          fontSize: 14, fontWeight: FontWeight.w400, color: text2),
      bodySmall: GoogleFonts.inter(
          fontSize: 12, fontWeight: FontWeight.w400, color: text3),
      labelLarge: GoogleFonts.inter(
          fontSize: 14, fontWeight: FontWeight.w600, color: text1, letterSpacing: 0.2),
      labelMedium: GoogleFonts.inter(
          fontSize: 12, fontWeight: FontWeight.w500, color: text2),
      labelSmall: GoogleFonts.inter(
          fontSize: 11, fontWeight: FontWeight.w500, color: text2),
    );

    final pill = RoundedRectangleBorder(borderRadius: BorderRadius.circular(999));
    OutlineInputBorder inputBorder(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c, width: w),
        );

    return ThemeData(
      brightness: brightness,
      fontFamily: GoogleFonts.inter().fontFamily,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      textTheme: textTheme,
      splashFactory: InkSparkle.splashFactory,

      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accent,
        onPrimary: dark ? AppColors.darkBackground : Colors.white,
        primaryContainer: accentSoft,
        onPrimaryContainer: dark ? AppColors.darkTextPrimary : AppColors.primaryDark,
        secondary: AppColors.secondary,
        onSecondary: Colors.white,
        secondaryContainer: dark ? AppColors.darkSurfaceAlt : AppColors.secondaryLight,
        onSecondaryContainer: dark ? AppColors.darkTextPrimary : AppColors.secondary,
        surface: surface,
        onSurface: text1,
        onSurfaceVariant: text2,
        surfaceContainerHighest: surfaceAlt,
        outline: divider,
        outlineVariant: divider,
        error: AppColors.error,
        onError: Colors.white,
      ),

      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: text1,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.fraunces(
            fontSize: 24, fontWeight: FontWeight.w400, color: text1, letterSpacing: -0.4),
        iconTheme: IconThemeData(color: text1),
      ),

      cardColor: surface,
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: divider),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: cta,
        labelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w500, color: text1),
        secondaryLabelStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: onCta),
        side: BorderSide(color: divider),
        shape: pill,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: bg,
        selectedItemColor: accent,
        unselectedItemColor: text3,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cta,
          foregroundColor: onCta,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 15),
          shape: pill,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: dark ? AppColors.darkBackground : Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 15),
          shape: pill,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text1,
          backgroundColor: surface,
          side: BorderSide(color: divider),
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 15),
          shape: pill,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cta,
        foregroundColor: onCta,
        elevation: 2,
        shape: const CircleBorder(),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? AppColors.darkInputFill : AppColors.lightInputFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        border: inputBorder(divider),
        enabledBorder: inputBorder(divider),
        focusedBorder: inputBorder(text1, 1.5),
        errorBorder: inputBorder(AppColors.error),
        hintStyle: GoogleFonts.inter(fontSize: 14, color: text3),
        labelStyle: GoogleFonts.inter(fontSize: 14, color: text2),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titleTextStyle: GoogleFonts.fraunces(
            fontSize: 24, fontWeight: FontWeight.w400, color: text1, letterSpacing: -0.4),
        contentTextStyle: GoogleFonts.inter(fontSize: 14, color: text2, height: 1.5),
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: cta,
        contentTextStyle: GoogleFonts.inter(fontSize: 14, color: onCta),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        behavior: SnackBarBehavior.floating,
      ),

      listTileTheme: ListTileThemeData(
        iconColor: text1,
        textColor: text1,
        titleTextStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w500, color: text1),
        subtitleTextStyle: GoogleFonts.inter(fontSize: 13, color: text2),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: surfaceAlt,
      ),

      dividerColor: divider,
      dividerTheme: DividerThemeData(color: divider, thickness: 1, space: 1),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return onCta;
          return text3;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return cta;
          return surfaceAlt;
        }),
        // Off: grey thumb in an outlined grey track. On: inverted ink track.
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return text3.withValues(alpha: 0.6);
        }),
        thumbIcon: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Icon(Icons.check_rounded, size: 16, color: cta);
          }
          return null;
        }),
      ),

      checkboxTheme: CheckboxThemeData(
        checkColor: WidgetStatePropertyAll(dark ? AppColors.darkBackground : Colors.white),
        fillColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? accent : Colors.transparent),
        side: BorderSide(color: text3, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),

      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: surfaceAlt,
        thumbColor: accent,
        overlayColor: accent.withValues(alpha: 0.16),
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: text1,
        unselectedLabelColor: text3,
        indicatorColor: accent,
        dividerColor: divider,
        labelStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    );
  }
}
