import 'package:material_ui/material_ui.dart';
import 'logic/scoring.dart';

const _petrol = Color(0xFF0F5A66), _orange = Color(0xFFC94F1C);

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final s = ColorScheme.fromSeed(seedColor: _petrol, brightness: b).copyWith(
    primary: dark ? const Color(0xFF7CCBD6) : _petrol,
    onPrimary: dark ? const Color(0xFF05262C) : Colors.white,
    primaryContainer: dark ? const Color(0xFF17434B) : const Color(0xFFD5E8E9),
    onPrimaryContainer: dark ? const Color(0xFFD6F1F4) : const Color(0xFF0A3C45),
    secondary: dark ? const Color(0xFFFF9A6B) : _orange,
    onSecondary: dark ? const Color(0xFF331003) : Colors.white,
    secondaryContainer: dark ? const Color(0xFF4A2A1C) : const Color(0xFFF9E1D3),
    onSecondaryContainer: dark ? const Color(0xFFFFDCCB) : const Color(0xFF5C2208),
    surface: dark ? const Color(0xFF12191C) : const Color(0xFFF6F3EC),
    onSurface: dark ? const Color(0xFFE9ECEB) : const Color(0xFF1C2628),
    onSurfaceVariant: dark ? const Color(0xFFABB7B9) : const Color(0xFF566365),
    surfaceContainerLowest: dark ? const Color(0xFF1A2327) : const Color(0xFFFFFFFF),
    surfaceContainerLow: dark ? const Color(0xFF1A2327) : const Color(0xFFFFFFFF),
    surfaceContainer: dark ? const Color(0xFF1D272B) : const Color(0xFFFCFAF6),
    surfaceContainerHigh: dark ? const Color(0xFF253136) : const Color(0xFFECE7DC),
    surfaceContainerHighest: dark ? const Color(0xFF2C3A40) : const Color(0xFFE4DED1),
    outlineVariant: dark ? const Color(0xFF324047) : const Color(0xFFDDD6C8),
  );
  final base = ThemeData(colorScheme: s, fontFamily: 'Golos', brightness: b, scaffoldBackgroundColor: s.surface);
  TextStyle? w(TextStyle? t, double size, FontWeight fw, [double h = 1.25]) =>
      t?.copyWith(fontSize: size, fontWeight: fw, height: h, letterSpacing: 0, color: s.onSurface);
  final t = base.textTheme;
  return base.copyWith(
    textTheme: t.copyWith(
      headlineMedium: w(t.headlineMedium, 26, FontWeight.w700, 1.18),
      titleLarge: w(t.titleLarge, 20, FontWeight.w700),
      titleMedium: w(t.titleMedium, 16.5, FontWeight.w600, 1.3),
      titleSmall: w(t.titleSmall, 14.5, FontWeight.w600, 1.3),
      bodyLarge: w(t.bodyLarge, 16.5, FontWeight.w400, 1.5),
      bodyMedium: w(t.bodyMedium, 15, FontWeight.w400, 1.45),
      bodySmall: w(t.bodySmall, 13.5, FontWeight.w400, 1.4)?.copyWith(color: s.onSurfaceVariant),
      labelLarge: w(t.labelLarge, 15, FontWeight.w600)?.copyWith(color: null),
      labelMedium: w(t.labelMedium, 13, FontWeight.w500),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: s.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: w(t.titleLarge, 18, FontWeight.w600),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: 'Golos', fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        side: BorderSide(color: s.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontFamily: 'Golos', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: s.surfaceContainerLowest,
      selectedColor: s.primaryContainer,
      side: BorderSide(color: s.outlineVariant),
      labelStyle: TextStyle(fontFamily: 'Golos', fontSize: 14, color: s.onSurface),
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: s.surfaceContainer,
      indicatorColor: s.primaryContainer,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith((x) =>
          IconThemeData(color: x.contains(WidgetState.selected) ? s.onPrimaryContainer : s.onSurfaceVariant)),
      labelTextStyle: WidgetStateProperty.resolveWith((x) => TextStyle(
          fontFamily: 'Golos',
          fontSize: 12,
          fontWeight: x.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
          color: x.contains(WidgetState.selected) ? s.onSurface : s.onSurfaceVariant)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: s.surfaceContainerLowest,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: s.outlineVariant)),
      enabledBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: s.outlineVariant)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      selectedIconTheme: IconThemeData(color: s.onPrimaryContainer),
      unselectedIconTheme: IconThemeData(color: s.onSurfaceVariant),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: s.primary, linearTrackColor: s.surfaceContainerHigh),
    dividerTheme: DividerThemeData(color: s.outlineVariant, thickness: 1, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

Color statusColor(BuildContext c, Status s) {
  final d = Theme.of(c).brightness == Brightness.dark;
  return switch (s) {
    Status.none => d ? const Color(0xFF3A494F) : const Color(0xFFCFC8B9),
    Status.pain => d ? const Color(0xFFC79BEB) : const Color(0xFF7B4AA8),
    Status.weak => d ? const Color(0xFFFF7A4D) : const Color(0xFFD2481B),
    Status.below => d ? const Color(0xFFF2BE5C) : const Color(0xFFE2A02C),
    Status.ok => d ? const Color(0xFF63B5AE) : const Color(0xFF4F9E98),
    Status.strong => d ? const Color(0xFF9FE3DA) : const Color(0xFF0F5A66),
  };
}
