import 'package:flutter/material.dart';
import 'db.dart';

// Legacy names kept so older code keeps compiling.
const rose = Color(0xFFD9638A);
const blush = Color(0xFFFFF8F1);
const petal = Color(0xFFFFE1EA);
const plum = Color(0xFF5A3447);

/// Controls light or dark mode for the whole app.
final themeMode = ValueNotifier<ThemeMode>(ThemeMode.light);
final themePalette = ValueNotifier<String>('rose');
const paletteSeeds = <String, Color>{
  'rose': Color(0xFFD9638A),
  'sage': Color(0xFF648B69),
  'ocean': Color(0xFF397DA8),
  'violet': Color(0xFF8064B5),
  'amber': Color(0xFFB27A28),
  'slate': Color(0xFF596B7D),
};
const paletteLabels = <String, String>{
  'rose': 'Rose', 'sage': 'Sage', 'ocean': 'Ocean',
  'violet': 'Violet', 'amber': 'Amber', 'slate': 'Slate',
};

Future<void> loadThemeFor(int userId) async {
  final u = await AppDb.instance.user(userId);
  themeMode.value = u['dark'] == 1 ? ThemeMode.dark : ThemeMode.light;
  themePalette.value = (u['palette'] as String?) ?? 'rose';
}

extension PaletteContext on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
}

class CatStyle {
  const CatStyle(this.icon, this.bg, this.fg);
  final IconData icon;
  final Color bg;
  final Color fg;
}

const categoryStyle = <String, CatStyle>{
  'School': CatStyle(Icons.school_rounded, Color(0xFFE9E1FF), Color(0xFF7A62C9)),
  'Work': CatStyle(Icons.work_rounded, Color(0xFFDCEBFF), Color(0xFF4A7BC0)),
  'Personal': CatStyle(Icons.favorite_rounded, Color(0xFFFFE0EA), Color(0xFFD45D84)),
  'Fitness': CatStyle(Icons.fitness_center_rounded, Color(0xFFDDEFD9), Color(0xFF5E8F5A)),
  'Self-care': CatStyle(Icons.spa_rounded, Color(0xFFFFE8D4), Color(0xFFD0803F)),
  'Other': CatStyle(Icons.auto_awesome_rounded, Color(0xFFFFF2C2), Color(0xFFB89420)),
};

Color priorityColor(String p) {
  switch (p) {
    case 'High':
      return const Color(0xFFD9638A);
    case 'Medium':
      return const Color(0xFFD9A441);
    default:
      return const Color(0xFF6FA06B);
  }
}

IconData priorityIcon(String p) =>
    p == 'High' ? Icons.flag_rounded : Icons.outlined_flag_rounded;

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFFD9638A),
  onPrimary: Colors.white,
  primaryContainer: Color(0xFFFFE1EA),
  onPrimaryContainer: Color(0xFF6E2342),
  secondary: Color(0xFF7FA37C),
  onSecondary: Colors.white,
  secondaryContainer: Color(0xFFE2EEDD),
  onSecondaryContainer: Color(0xFF34523A),
  error: Color(0xFFC94A5D),
  onError: Colors.white,
  surface: Color(0xFFFFF8F1),
  onSurface: Color(0xFF5A3447),
  surfaceContainerLowest: Color(0xFFFFFDFB),
  surfaceContainerHighest: Color(0xFFFCEBEF),
  onSurfaceVariant: Color(0xFF8A6577),
  outline: Color(0xFFE9C3D0),
  outlineVariant: Color(0xFFF4DCE3),
);

const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFF29AB8),
  onPrimary: Color(0xFF4A1830),
  primaryContainer: Color(0xFF5A2D42),
  onPrimaryContainer: Color(0xFFFFE1EA),
  secondary: Color(0xFF9DBE98),
  onSecondary: Color(0xFF1F3323),
  secondaryContainer: Color(0xFF35503A),
  onSecondaryContainer: Color(0xFFE2EEDD),
  error: Color(0xFFFF8FA0),
  onError: Color(0xFF4A0F1A),
  surface: Color(0xFF211820),
  onSurface: Color(0xFFFFF1E6),
  surfaceContainerLowest: Color(0xFF2E222B),
  surfaceContainerHighest: Color(0xFF3A2B35),
  onSurfaceVariant: Color(0xFFD3B9C4),
  outline: Color(0xFF6B4D5C),
  outlineVariant: Color(0xFF4A3641),
);

RoundedRectangleBorder _round(double r) =>
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));

OutlineInputBorder _field(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(20),
    borderSide: BorderSide(color: c, width: w));

ThemeData buildTheme(Brightness brightness) {
  final seed = paletteSeeds[themePalette.value] ?? paletteSeeds['rose']!;
  final generated = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
  // Keep the app's surfaces softly tinted by the selected palette instead of
  // using a flat grey background. The tint is deliberately subtle for readability.
  final lightSurface = Color.lerp(Colors.white, seed, 0.035)!;
  final lightContainer = Color.lerp(Colors.white, seed, 0.075)!;
  final s = generated.copyWith(
    surface: brightness == Brightness.dark ? const Color(0xFF211D24) : lightSurface,
    onSurface: brightness == Brightness.dark ? const Color(0xFFF7F1F7) : const Color(0xFF302832),
    surfaceContainerLowest: brightness == Brightness.dark ? const Color(0xFF2B252F) : Colors.white,
    surfaceContainerHighest: brightness == Brightness.dark ? const Color(0xFF39313D) : lightContainer,
    onSurfaceVariant: brightness == Brightness.dark ? const Color(0xFFD0C4D2) : const Color(0xFF756A77),
    outline: brightness == Brightness.dark ? const Color(0xFF6A5B6D) : Color.lerp(seed, Colors.white, 0.66)!,
    outlineVariant: brightness == Brightness.dark ? const Color(0xFF4C414F) : Color.lerp(seed, Colors.white, 0.84)!,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Nunito',
    colorScheme: s,
    scaffoldBackgroundColor: s.surface,
    textTheme: const TextTheme(
      bodyLarge: TextStyle(fontSize: 17),
      bodyMedium: TextStyle(fontSize: 16),
      bodySmall: TextStyle(fontSize: 14),
      titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
    dividerTheme: DividerThemeData(
      color: s.outlineVariant.withAlpha(190),
      thickness: 1,
      space: 1,
    ),
    iconTheme: IconThemeData(color: s.onSurfaceVariant),
    appBarTheme: AppBarTheme(
      backgroundColor: s.surface,
      foregroundColor: s.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
          fontFamily: 'Nunito',
          color: s.onSurface,
          fontSize: 24,
          fontWeight: FontWeight.w800),
    ),
    cardTheme: CardThemeData(
      color: s.surfaceContainerLowest,
      elevation: 0,
      shadowColor: s.primary.withAlpha(18),
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.symmetric(vertical: 7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(color: s.outlineVariant.withAlpha(210)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: s.surfaceContainerLowest,
      border: _field(s.outlineVariant),
      enabledBorder: _field(s.outline),
      focusedBorder: _field(s.primary, 2),
      errorBorder: _field(s.error),
      focusedErrorBorder: _field(s.error, 2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
              fontFamily: 'Nunito', fontSize: 16, fontWeight: FontWeight.w800)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: const StadiumBorder(),
          side: BorderSide(color: s.outline),
          textStyle: const TextStyle(
              fontFamily: 'Nunito', fontSize: 15, fontWeight: FontWeight.w700)),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
              fontFamily: 'Nunito', fontWeight: FontWeight.w800)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: s.surfaceContainerLowest,
      selectedColor: s.primaryContainer,
      side: BorderSide(color: s.outline),
      labelStyle: TextStyle(
          fontFamily: 'Nunito', fontWeight: FontWeight.w700, color: s.onSurface),
      shape: const StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: s.primaryContainer,
        selectedForegroundColor: s.onPrimaryContainer,
        side: BorderSide(color: s.outline),
        textStyle: const TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w700),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: s.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      indicatorColor: s.primaryContainer,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
          fontFamily: 'Nunito',
          fontSize: 13,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w600)),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: s.primary,
        foregroundColor: s.onPrimary,
        elevation: 1,
        shape: _round(22)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? s.onPrimary : s.outline),
      trackColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.selected) ? s.primary : s.outlineVariant),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    dialogTheme: DialogThemeData(
        backgroundColor: s.surfaceContainerLowest, shape: _round(28)),
    snackBarTheme: SnackBarThemeData(
        backgroundColor: s.onSurface,
        contentTextStyle: TextStyle(fontFamily: 'Nunito', color: s.surface),
        behavior: SnackBarBehavior.floating,
        shape: _round(18)),
  );
}
