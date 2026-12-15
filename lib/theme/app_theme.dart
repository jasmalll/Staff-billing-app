import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Page transition used for every pushed route: a short fade with a small
/// horizontal slide. Cheap to render (no blur, no layers beyond Fade/Slide).
class PremiumPageTransitionsBuilder extends PageTransitionsBuilder {
  const PremiumPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return child;
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0.05, 0), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}

/// Central theme factory for CaterPro (dark + light). Colours are taken from
/// the existing [AppColors] palette so every screen keeps working in both modes.
class AppTheme {
  AppTheme._();

  static const Color deepTeal = Color(0xFF103B43);
  static const Color accentMint = Color(0xFF8CE6C1);
  static const Color emerald = Color(0xFF34D399);

  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;

    final background = dark ? const Color(0xFF000000) : AppColors.background;
    final surface = dark ? const Color(0xFF111111) : Colors.white;
    final inputSurface = dark ? const Color(0xFF202020) : const Color(0xFFF7FAF8);
    final border = dark ? const Color(0xFF414141) : AppColors.borderSubtle;
    final outlineVariant = dark ? const Color(0xFF303030) : AppColors.borderSubtle;

    final generatedScheme = ColorScheme.fromSeed(
      seedColor: dark ? accentMint : deepTeal,
      brightness: brightness,
      primary: dark ? accentMint : deepTeal,
      onPrimary: dark ? const Color(0xFF062016) : Colors.white,
      secondary: dark ? const Color(0xFF78DDB5) : AppColors.success,
      surface: surface,
      onSurface: dark ? const Color(0xFFF5F5F5) : AppColors.textPrimary,
      onSurfaceVariant: dark ? const Color(0xFFBDBDBD) : AppColors.textSecondary,
      error: dark ? const Color(0xFFFF777F) : AppColors.danger,
      outline: border,
      outlineVariant: outlineVariant,
    );
    final scheme = dark
        ? generatedScheme.copyWith(
            surfaceContainerLowest: const Color(0xFF080808),
            surfaceContainerLow: const Color(0xFF101010),
            surfaceContainer: const Color(0xFF181818),
            surfaceContainerHigh: const Color(0xFF222222),
            surfaceContainerHighest: const Color(0xFF292929),
          )
        : generatedScheme;
    final radius = BorderRadius.circular(20);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: background,
      primaryColor: scheme.primary,
      visualDensity: VisualDensity.standard,
      fontFamily: 'Roboto',
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: PremiumPageTransitionsBuilder(),
        TargetPlatform.iOS: PremiumPageTransitionsBuilder(),
        TargetPlatform.macOS: PremiumPageTransitionsBuilder(),
        TargetPlatform.windows: PremiumPageTransitionsBuilder(),
        TargetPlatform.linux: PremiumPageTransitionsBuilder(),
        TargetPlatform.fuchsia: PremiumPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? background : deepTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 20,
        toolbarHeight: 68,
        iconTheme: const IconThemeData(color: Colors.white),
        titleTextStyle: const TextStyle(
          color: Colors.white, fontSize: 20,
          fontWeight: FontWeight.w800, letterSpacing: -.45,
        ),
      ),
      textTheme: Typography.material2021().black.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ).copyWith(
        headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -.6, color: scheme.onSurface),
        titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.35, color: scheme.onSurface),
        titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: scheme.onSurface),
        bodyMedium: TextStyle(fontSize: 14, height: 1.4, color: scheme.onSurface),
        bodySmall: TextStyle(fontSize: 12, height: 1.35, color: scheme.onSurfaceVariant),
        labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: .2, color: scheme.onSurfaceVariant),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: border)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: inputSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
        hintStyle: TextStyle(
          color: dark ? const Color(0xFFAAAAAA) : scheme.onSurfaceVariant.withValues(alpha: .75),
          fontSize: 14,
        ),
        labelStyle: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        floatingLabelStyle: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: border)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: border)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide(color: scheme.primary, width: 1.8)),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: .28),
        selectionHandleColor: scheme.primary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(
        backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary, elevation: 0,
        minimumSize: const Size(48, 50), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      )),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        backgroundColor: scheme.primary, foregroundColor: scheme.onPrimary, minimumSize: const Size(48, 50),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      )),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        foregroundColor: scheme.primary, side: BorderSide(color: border), minimumSize: const Size(44, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      )),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: outlineVariant),
      ),
      dividerTheme: DividerThemeData(color: outlineVariant, thickness: 1, space: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: dark ? const Color(0xFF242424) : deepTeal,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface, surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: scheme.primary, linearTrackColor: outlineVariant),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? scheme.primary.withValues(alpha: .28) : outlineVariant),
      ),
    );
  }
}
