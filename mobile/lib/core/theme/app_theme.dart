import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_radius.dart';
import 'app_spacing.dart';
import 'app_typography.dart';
import '../routing/page_transitions.dart';

/// GameAll Design System 2026 — one centralized Material 3 theme, built
/// twice (light + dark) from the same [AppColorTokens] source so both
/// stay in lockstep. Dark is the primary visual direction (spec); light is
/// a proper, independently-tuned palette rather than a naive inversion.
/// System status-bar / navigation-bar styling for a given theme — dark
/// icons on the light theme, light icons on the dark theme, so the system
/// bar never reads invisible against the app ground.
SystemUiOverlayStyle systemOverlayFor(AppColorTokens tokens, Brightness b) {
  final isLight = b == Brightness.light;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: isLight ? Brightness.dark : Brightness.light,
    statusBarBrightness: isLight ? Brightness.light : Brightness.dark,
    systemNavigationBarColor: tokens.surface0,
    systemNavigationBarIconBrightness:
        isLight ? Brightness.dark : Brightness.light,
    systemNavigationBarDividerColor: Colors.transparent,
  );
}

class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(AppColorTokens.light, Brightness.light);

  static ThemeData dark() => _build(AppColorTokens.dark, Brightness.dark);

  static ThemeData _build(AppColorTokens tokens, Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: tokens.primary,
      brightness: brightness,
      primary: tokens.primary,
      onPrimary: tokens.onPrimary,
      surface: tokens.surface1,
      onSurface: tokens.textPrimary,
      error: tokens.destructive,
    );

    final textTheme = AppTypography.textTheme(primaryText: tokens.textPrimary, secondaryText: tokens.textSecondary);
    // Button labels (every kind) sit one step lighter than the surrounding text so a button reads as
    // an action, not a heading. Only the weight changes — size and colour stay as the theme sets them.
    final buttonText = textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w500);
    final base = ThemeData(colorScheme: colorScheme, useMaterial3: true, brightness: brightness, textTheme: textTheme);

    // Status-bar / nav-bar icons must contrast the app ground: dark icons on
    // the light theme, light icons on the dark theme. Without this the
    // system bar reads white-on-white in light mode and vanishes.
    final overlay = systemOverlayFor(tokens, brightness);

    return base.copyWith(
      scaffoldBackgroundColor: tokens.surface0,
      extensions: [tokens],
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: tokens.surface0,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        systemOverlayStyle: overlay,
      ),
      cardTheme: CardThemeData(
        color: tokens.surface1,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: tokens.borderColor),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: tokens.primary,
          foregroundColor: tokens.onPrimary,
          disabledBackgroundColor: tokens.primary.withValues(alpha: 0.35),
          disabledForegroundColor: tokens.onPrimary.withValues(alpha: 0.6),
          minimumSize: const Size.fromHeight(AppSpacing.huge),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          // Pill, per the button design.
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
          textStyle: buttonText,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          // Minimum HEIGHT only. Size.fromHeight sets the minimum *width* to
          // double.infinity, which is right for a full-width button but
          // breaks every OutlinedButton sitting inline in a Row — the row
          // then has a child demanding infinite width and its layout
          // collapses, silently and without an exception. Widgets that want
          // the full-width form ask for it themselves (see SecondaryButton).
          minimumSize: const Size(0, AppSpacing.huge),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
          side: BorderSide(color: tokens.borderColor),
          foregroundColor: tokens.textPrimary,
          backgroundColor: tokens.surface2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
          minimumSize: const Size(0, AppSpacing.huge),
          foregroundColor: tokens.primary,
          textStyle: buttonText,
        ),
      ),
      // FilledButton had no theme, so it fell back to the heavier default label weight.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(textStyle: buttonText),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(AppSpacing.huge, AppSpacing.huge),
          foregroundColor: tokens.textPrimary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: tokens.surface2,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
        labelStyle: TextStyle(color: tokens.textSecondary),
        hintStyle: TextStyle(color: tokens.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: tokens.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: tokens.borderColor),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: tokens.borderColor.withValues(alpha: 0.5)),
        ),
        // GameAll Green ring on focus (spec §"Borders": "Focused: GameAll
        // Green glow/ring") — a clearly stronger 2px border stands in for a
        // literal glow here since InputBorder can't paint a soft shadow.
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: tokens.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: tokens.destructive),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: tokens.destructive, width: 2),
        ),
      ),
      dividerTheme: DividerThemeData(color: tokens.borderColor, space: 1, thickness: 1),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: tokens.surface1,
        selectedItemColor: tokens.primary,
        unselectedItemColor: tokens.textSecondary,
        type: BottomNavigationBarType.fixed,
        showUnselectedLabels: true,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surface1,
        indicatorColor: tokens.primary.withValues(alpha: 0.16),
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return textTheme.labelSmall?.copyWith(color: selected ? tokens.primary : tokens.textSecondary, fontWeight: selected ? FontWeight.w700 : FontWeight.w500);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? tokens.primary : tokens.textSecondary);
        }),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: tokens.surface2,
        selectedColor: tokens.primary.withValues(alpha: 0.16),
        labelStyle: TextStyle(color: tokens.textPrimary, fontWeight: FontWeight.w500),
        secondaryLabelStyle: TextStyle(color: tokens.onPrimary, fontWeight: FontWeight.w500),
        side: BorderSide(color: tokens.borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: BorderSide(color: tokens.borderColor),
        ),
      ),
      // Every route moves the same way, even ones not wrapped in slideOver / fadeThrough.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AppPageTransitionsBuilder(),
          TargetPlatform.iOS: AppPageTransitionsBuilder(),
          TargetPlatform.windows: AppPageTransitionsBuilder(),
          TargetPlatform.macOS: AppPageTransitionsBuilder(),
          TargetPlatform.linux: AppPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AppPageTransitionsBuilder(),
        },
      ),
      // ⋮ menus and any other popup list: the same soft rounded card as the dropdowns.
      popupMenuTheme: PopupMenuThemeData(
        color: tokens.surface1,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: tokens.isLight ? 0.22 : 0.6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: tokens.borderColor.withValues(alpha: tokens.isLight ? 0.6 : 1)),
        ),
        menuPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        textStyle: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: tokens.textPrimary),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: tokens.surface3,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: tokens.surface3,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xxl)),
        ),
        showDragHandle: true,
        dragHandleColor: tokens.borderColor,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: tokens.surface4,
        contentTextStyle: TextStyle(color: tokens.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: tokens.primary),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Colors.white : tokens.textSecondary),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? tokens.primary : tokens.surface2),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? Colors.transparent : tokens.borderColor),
      ),
    );
  }
}