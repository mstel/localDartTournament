import 'package:flutter/material.dart';

const Color _christmasPrimary = Color(0xFF183D32);
const Color _christmasDarkAccent = Color(0xFF72D58D);

/// Foreground/accent color that stays readable in Christmas + dark mode.
///
/// All other themes keep the regular `colorScheme.primary`, so this is a
/// drop-in replacement for foreground usages of `primary`.
Color appAccentColor(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  if (scheme.brightness == Brightness.dark &&
      scheme.primary == _christmasPrimary) {
    return _christmasDarkAccent;
  }
  return scheme.primary;
}

/// Style for `IconButton.filled` and `IconButton.filledTonal` action buttons.
///
/// Christmas uses a solid fir-green fill with white icons in both brightnesses.
/// The club light design keeps its white surface with primary-colored icons;
/// club dark keeps the Material default.
ButtonStyle? filledIconButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  if (scheme.primary == _christmasPrimary) {
    return IconButton.styleFrom(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      disabledBackgroundColor: scheme.onSurface.withValues(alpha: .12),
      disabledForegroundColor: scheme.onSurface.withValues(alpha: .38),
    );
  }
  if (scheme.brightness == Brightness.light) {
    return IconButton.styleFrom(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.primary,
      disabledBackgroundColor: scheme.surfaceContainerHighest,
      disabledForegroundColor: scheme.onSurface.withValues(alpha: .38),
    );
  }
  return null;
}

/// Club-inspired color palette for DC Unzenberg/Heinzenbach.
ThemeData buildDartTournamentTheme({bool christmas = false}) =>
    _buildTheme(isDark: false, christmas: christmas);

ThemeData buildDartTournamentDarkTheme({bool christmas = false}) =>
    _buildTheme(isDark: true, christmas: christmas);

ThemeData _buildTheme({required bool isDark, required bool christmas}) {
  final ink = isDark ? const Color(0xFFF5F3ED) : const Color(0xFF191B20);
  final primary = christmas
      ? _christmasPrimary
      : (isDark ? const Color(0xFFD49B44) : const Color(0xFFB5811E));
  final bg = isDark ? const Color(0xFF121316) : const Color(0xFFF7F5F0);
  final surface = isDark ? const Color(0xFF1B1D24) : const Color(0xFFFFFFFF);
  final surfaceSecondary = isDark
      ? const Color(0xFF242731)
      : const Color(0xFFF1EFEA);
  final primaryContainer = christmas
      ? (isDark ? const Color(0xFF1C3F35) : const Color(0xFFDCEBE3))
      : (isDark ? const Color(0xFF382B14) : const Color(0xFFFCEECF));
  final onPrimaryContainer = christmas
      ? (isDark ? const Color(0xFFE3F2E9) : const Color(0xFF10251D))
      : (isDark ? const Color(0xFFFDE8B5) : const Color(0xFF281C03));

  final scheme =
      (isDark
              ? ColorScheme.fromSeed(
                  seedColor: primary,
                  brightness: Brightness.dark,
                )
              : ColorScheme.fromSeed(
                  seedColor: primary,
                  brightness: Brightness.light,
                ))
          .copyWith(
            primary: primary,
            onPrimary: christmas ? Colors.white : const Color(0xFF121316),
            primaryContainer: primaryContainer,
            onPrimaryContainer: onPrimaryContainer,
            secondary: christmas
                ? (isDark ? const Color(0xFF72D58D) : const Color(0xFF176B39))
                : (isDark ? const Color(0xFFB0B4C0) : const Color(0xFF2D323E)),
            onSecondary: isDark ? const Color(0xFF121316) : Colors.white,
            tertiary: christmas
                ? (isDark ? const Color(0xFF72D58D) : const Color(0xFF176B39))
                : primary,
            secondaryContainer: surfaceSecondary,
            surface: surface,
            onSurface: ink,
            onSurfaceVariant: isDark
                ? const Color(0xFFA5AAB7)
                : const Color(0xFF5B606D),
            outline: isDark ? const Color(0xFF3E4351) : const Color(0xFF757065),
            outlineVariant: isDark
                ? const Color(0xFF2A2E38)
                : const Color(0xFFE2DDD2),
          );

  final christmasDark = christmas && isDark;
  final accent = christmasDark ? _christmasDarkAccent : primary;
  final contextualForeground = christmasDark
      ? WidgetStateProperty.resolveWith<Color>((states) {
          return states.contains(WidgetState.disabled)
              ? scheme.onSurface.withValues(alpha: .38)
              : accent;
        })
      : null;

  final outlinedButtonStyle = OutlinedButton.styleFrom(
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
  );
  final resolvedOutlinedButtonStyle = christmasDark
      ? outlinedButtonStyle.copyWith(
          foregroundColor: contextualForeground,
          side: WidgetStatePropertyAll(BorderSide(color: accent)),
        )
      : outlinedButtonStyle;
  final textButtonStyle = TextButton.styleFrom(
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  );
  final resolvedTextButtonStyle = christmasDark
      ? textButtonStyle.copyWith(foregroundColor: contextualForeground)
      : textButtonStyle;

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: isDark ? Brightness.dark : Brightness.light,
  );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: scheme.outlineVariant),
  );
  final filledButtonStyle = FilledButton.styleFrom(
    minimumSize: const Size(48, 48),
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
  );
  // Christmas keeps one high-contrast action style in both brightnesses:
  // solid fir green with white labels, including tonal FilledButton variants.
  // Club light keeps white surfaces with gold labels; club dark keeps the
  // regular Material filled-button appearance.
  final actionButtonStyle = christmas
      ? filledButtonStyle.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: .12)
                : scheme.primary;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: .38)
                : scheme.onPrimary;
          }),
        )
      : isDark
      ? filledButtonStyle
      : filledButtonStyle.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? scheme.surfaceContainerHighest
                : scheme.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: .38)
                : primary;
          }),
        );

  return base.copyWith(
    scaffoldBackgroundColor: bg,
    textTheme: base.textTheme
        .apply(bodyColor: ink, displayColor: ink)
        .copyWith(
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -1,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -.6,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.45),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.4),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        color: ink,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: rounded.copyWith(side: BorderSide(color: scheme.outlineVariant)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: accent, width: 2),
      ),
      floatingLabelStyle: christmasDark ? TextStyle(color: accent) : null,
    ),
    filledButtonTheme: FilledButtonThemeData(style: actionButtonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: resolvedOutlinedButtonStyle,
    ),
    textButtonTheme: TextButtonThemeData(style: resolvedTextButtonStyle),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      iconColor: accent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide.none,
      backgroundColor: scheme.secondaryContainer,
      selectedColor: scheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        color: scheme.onSurface,
        fontWeight: FontWeight.bold,
      ),
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(
        color: scheme.onSurface,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: isDark
          ? const Color(0xFF282C36)
          : const Color(0xFF191B20),
      contentTextStyle: base.textTheme.bodyMedium?.copyWith(
        color: Colors.white,
      ),
      actionTextColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 24),
    dataTableTheme: DataTableThemeData(
      headingRowColor: WidgetStatePropertyAll(scheme.secondaryContainer),
      headingTextStyle: base.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: ink,
      ),
      dividerThickness: .6,
      horizontalMargin: 20,
      columnSpacing: 28,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: accent,
      unselectedLabelColor: scheme.onSurfaceVariant,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: scheme.outlineVariant,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      textStyle: base.textTheme.bodyLarge?.copyWith(color: ink),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: accent,
      collapsedIconColor: scheme.onSurfaceVariant,
      tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    tooltipTheme: TooltipThemeData(
      textStyle: TextStyle(
        color: isDark ? const Color(0xFFF5F3ED) : Colors.white,
        fontSize: 12,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF282C36) : const Color(0xFF191B20),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(12),
    ),
  );
}
