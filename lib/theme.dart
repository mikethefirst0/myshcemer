import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'palette.dart';
import 'logic/scoring.dart';

ColorScheme _petrol(bool dark) {
  const p = Color(0xFF0F5A66), o = Color(0xFFC94F1C);
  return ColorScheme.fromSeed(seedColor: p, brightness: dark ? Brightness.dark : Brightness.light).copyWith(
    primary: dark ? const Color(0xFF7CCBD6) : p,
    onPrimary: dark ? const Color(0xFF05262C) : Colors.white,
    primaryContainer: dark ? const Color(0xFF17434B) : const Color(0xFFD5E8E9),
    onPrimaryContainer: dark ? const Color(0xFFD6F1F4) : const Color(0xFF0A3C45),
    secondary: dark ? const Color(0xFFFF9A6B) : o,
    onSecondary: dark ? const Color(0xFF331003) : Colors.white,
    secondaryContainer: dark ? const Color(0xFF4A2A1C) : const Color(0xFFF9E1D3),
    onSecondaryContainer: dark ? const Color(0xFFFFDCCB) : const Color(0xFF5C2208),
    surface: dark ? const Color(0xFF0B1518) : const Color(0xFFEDF2F2),
    onSurface: dark ? const Color(0xFFE8EEEE) : const Color(0xFF12262B),
    onSurfaceVariant: dark ? const Color(0xFFA7B9BD) : const Color(0xFF4C6066),
    surfaceContainerLowest: dark ? const Color(0xFF13232A) : const Color(0xFFFFFFFF),
    surfaceContainerLow: dark ? const Color(0xFF13232A) : const Color(0xFFFFFFFF),
    surfaceContainer: dark ? const Color(0xFF101D22) : const Color(0xFFFFFFFF),
    surfaceContainerHigh: dark ? const Color(0xFF1F343C) : const Color(0xFFE2EAEB),
    surfaceContainerHighest: dark ? const Color(0xFF2A434C) : const Color(0xFFD3DEE0),
    outlineVariant: dark ? const Color(0xFF2A424B) : const Color(0xFFCEDADC),
  );
}

/// Остальные палитры строятся по тонам HCT: контраст текста и фона задан самой системой.
ColorScheme _fromPal(Pal p, bool dark) {
  final b = dark ? Brightness.dark : Brightness.light;
  final s = ColorScheme.fromSeed(
    seedColor: p.seed,
    brightness: b,
    dynamicSchemeVariant: p.neutral ? DynamicSchemeVariant.neutral : DynamicSchemeVariant.tonalSpot,
  );
  final a = ColorScheme.fromSeed(
    seedColor: p.accent,
    brightness: b,
    dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
  );
  final card = dark ? s.surfaceContainer : s.surfaceContainerLowest;
  Color wash(Color c, double t) => Color.alphaBlend(c.withValues(alpha: t), card);
  // Нейтральная палитра держится на чёрном и белом, цвет остаётся акценту.
  final main = p.neutral ? s.onSurface : s.primary;
  return s.copyWith(
    primary: main,
    onPrimary: p.neutral ? (dark ? s.surfaceContainerLowest : Colors.white) : s.onPrimary,
    primaryContainer: wash(main, dark ? .24 : .15),
    onPrimaryContainer: s.onSurface,
    secondary: a.primary,
    onSecondary: a.onPrimary,
    secondaryContainer: wash(a.primary, dark ? .22 : .14),
    onSecondaryContainer: s.onSurface,
    surface: dark ? s.surfaceContainerLowest : s.surfaceContainer,
    surfaceContainerLowest: card,
    surfaceContainerLow: card,
    surfaceContainer: dark ? s.surfaceContainerLow : s.surfaceContainerLowest,
    surfaceContainerHighest: dark ? s.surfaceBright : s.surfaceDim,
  );
}

final _cache = <(Color, Color, Brightness, bool), ThemeData>{};

/// Тема для текущей палитры сцены.
ThemeData buildTheme(Brightness b) =>
    _cache.putIfAbsent((Stage.pal.seed, Stage.pal.bg, b, Stage.black), () => _build(b));

ThemeData _build(Brightness b) {
  final dark = b == Brightness.dark;
  var s = Stage.pal.id == 'petrol' ? _petrol(dark) : _fromPal(Stage.pal, dark);
  if (dark && Stage.black) {
    Color k(Color c, double t) => Color.lerp(c, Colors.black, t)!;
    s = s.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: k(s.surfaceContainerLowest, .35),
      surfaceContainerLow: k(s.surfaceContainerLow, .35),
      surfaceContainer: k(s.surfaceContainer, .5),
      surfaceContainerHigh: k(s.surfaceContainerHigh, .25),
    );
  }
  final base = ThemeData(colorScheme: s, fontFamily: 'Golos', brightness: b, scaffoldBackgroundColor: s.surface);
  TextStyle? w(TextStyle? t, double size, FontWeight fw, [double h = 1.25]) =>
      t?.copyWith(fontSize: size, fontWeight: fw, height: h, letterSpacing: 0, color: s.onSurface);
  final t = base.textTheme;
  return base.copyWith(
    textTheme: t.copyWith(
      headlineMedium: w(t.headlineMedium, 27, FontWeight.w700, 1.16),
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
      titleTextStyle: w(t.titleLarge, 21, FontWeight.w700),
    ),
    filledButtonTheme: FilledButtonThemeData(
      variant: StyleVariant.material3Expressive,
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 56),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        textStyle: const TextStyle(fontFamily: 'Golos', fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: const IconButtonThemeData(variant: StyleVariant.material3Expressive),
    outlinedButtonTheme: OutlinedButtonThemeData(
      variant: StyleVariant.material3Expressive,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        side: BorderSide(color: s.outlineVariant),
        textStyle: const TextStyle(fontFamily: 'Golos', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: s.surfaceContainerLowest,
      selectedColor: s.primaryContainer,
      side: BorderSide(color: s.outlineVariant),
      labelStyle: TextStyle(fontFamily: 'Golos', fontSize: 14, color: s.onSurface),
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: s.surfaceContainer,
      indicatorColor: s.primaryContainer,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith(
        (x) => IconThemeData(color: x.contains(WidgetState.selected) ? s.onPrimaryContainer : s.onSurfaceVariant),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (x) => TextStyle(
          fontFamily: 'Golos',
          fontSize: 12,
          fontWeight: x.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
          color: x.contains(WidgetState.selected) ? s.onSurface : s.onSurfaceVariant,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: s.surfaceContainerLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: s.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: s.outlineVariant),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      selectedIconTheme: IconThemeData(color: s.onPrimaryContainer),
      unselectedIconTheme: IconThemeData(color: s.onSurfaceVariant),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: s.primary, linearTrackColor: s.surfaceContainerHigh),
    dividerTheme: DividerThemeData(color: s.outlineVariant, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: s.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
  );
}

Color statusColor(BuildContext c, Status s) {
  final d = Theme.of(c).brightness == Brightness.dark;
  return switch (s) {
    Status.none =>
      Theme.of(c).colorScheme.surface == Stage.bg
          ? Stage.line
          : d
          ? const Color(0xFF41666F)
          : const Color(0xFFBFCBCD),
    Status.pain => d ? const Color(0xFFC79BEB) : const Color(0xFF7B4AA8),
    Status.weak => d ? const Color(0xFFFF7A4D) : const Color(0xFFD2481B),
    Status.below => d ? const Color(0xFFF2BE5C) : const Color(0xFFE2A02C),
    Status.ok => d ? const Color(0xFF63B5AE) : const Color(0xFF4F9E98),
    Status.strong => d ? const Color(0xFF9FE3DA) : const Color(0xFF0F5A66),
  };
}

final _stages = <Color, ThemeData>{};

/// Тёмная сцена с фигурой одинакова в обеих темах.
ThemeData get stageTheme => _stages.putIfAbsent(Stage.bg, () {
  final b = buildTheme(Brightness.dark);
  final s = b.colorScheme.copyWith(
    surface: Stage.bg,
    surfaceContainerLowest: Stage.bg,
    surfaceContainerHigh: Stage.panel,
    surfaceContainerHighest: Stage.panelHi,
    outlineVariant: Stage.line,
    onSurface: Stage.cream,
    onSurfaceVariant: Stage.soft,
    primary: Stage.cream,
    onPrimary: Stage.bg,
  );
  final t = b.textTheme;
  return b.copyWith(
    colorScheme: s,
    scaffoldBackgroundColor: Stage.bg,
    textTheme: t
        .apply(bodyColor: Stage.cream, displayColor: Stage.cream)
        .copyWith(
          bodySmall: t.bodySmall?.copyWith(color: s.onSurfaceVariant),
          labelLarge: t.labelLarge,
        ),
    appBarTheme: b.appBarTheme.copyWith(
      backgroundColor: Stage.bg,
      foregroundColor: Stage.cream,
      titleTextStyle: b.appBarTheme.titleTextStyle?.copyWith(color: Stage.cream),
      systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Stage.cream)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      variant: StyleVariant.material3Expressive,
      style: b.outlinedButtonTheme.style!.copyWith(
        foregroundColor: const WidgetStatePropertyAll(Stage.cream),
        side: WidgetStatePropertyAll(BorderSide(color: Color.lerp(Stage.bg, Stage.cream, .4)!)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      variant: StyleVariant.material3Expressive,
      style: b.filledButtonTheme.style!.copyWith(
        backgroundColor: const WidgetStatePropertyAll(Stage.cream),
        foregroundColor: WidgetStatePropertyAll(Stage.bg),
      ),
    ),
  );
});
