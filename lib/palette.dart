import 'package:material_ui/material_ui.dart';

/// Палитра приложения. Цвет мышцы подобран так, чтобы читаться и на светлой фигуре, и на тёмной сцене.
class Pal {
  final String id, name;
  final Color seed, accent, bg, muscle, band;
  final bool neutral;
  const Pal(this.id, this.name, this.seed, this.accent, this.bg, this.muscle, this.band, {this.neutral = false});

  /// Палитра из цвета обоев Android 12 и новее.
  factory Pal.wallpaper(Color seed) {
    final l = ColorScheme.fromSeed(seedColor: seed);
    final hue = HSLColor.fromColor(l.primary).hue;
    final warm = hue < 55 || hue > 335;
    return Pal(
      'wall',
      'Из обоев',
      seed,
      l.tertiary,
      Color.lerp(l.primary, Colors.black, .48)!,
      warm ? const Color(0xFF1FA294) : const Color(0xFFFF7A3D),
      warm ? const Color(0xFFF2B84B) : const Color(0xFF6FD3C0),
    );
  }
}

const palettes = [
  Pal(
    'petrol',
    'Петроль',
    Color(0xFF0F5A66),
    Color(0xFFC94F1C),
    Color(0xFF103C46),
    Color(0xFFFF7A3D),
    Color(0xFF5FD0B2),
  ),
  Pal(
    'graphite',
    'Графит',
    Color(0xFF3E4A55),
    Color(0xFF1F5FD0),
    Color(0xFF23292F),
    Color(0xFF3D8BFF),
    Color(0xFFFFC857),
    neutral: true,
  ),
  Pal('forest', 'Лес', Color(0xFF2E6B3F), Color(0xFFB04A12), Color(0xFF17382A), Color(0xFFF56A35), Color(0xFFF0C75E)),
  Pal(
    'indigo',
    'Индиго',
    Color(0xFF3F51B5),
    Color(0xFFB8305F),
    Color(0xFF1F2652),
    Color(0xFFFF5C7A),
    Color(0xFF6FD3E8),
  ),
  Pal('plum', 'Слива', Color(0xFF7A3E86), Color(0xFF9A5B00), Color(0xFF3A2145), Color(0xFFFF7F50), Color(0xFF8BD6B8)),
  Pal('clay', 'Глина', Color(0xFF9A4A2F), Color(0xFF1C6B72), Color(0xFF43261C), Color(0xFF1FA294), Color(0xFFF2B84B)),
];

Pal palOf(String id, [Color? wall]) => id == 'wall' && wall != null
    ? Pal.wallpaper(wall)
    : palettes.firstWhere((p) => p.id == id, orElse: () => palettes.first);

/// Цвета сцены, на которой стоят фигура и карта тела. Меняются вместе с палитрой.
class Stage {
  static const cream = Color(0xFFF4F2ED);
  static const far = Color(0xFFA6BABA);
  static const cloth = Color(0xFFD3D6CB);
  static Pal pal = palettes.first;
  static bool black = false;
  static late Color bg, muscle, band, prop, panel, panelHi, line, soft;
  static bool _ready = _set();

  static bool _set() {
    final b = black ? Color.lerp(pal.bg, Colors.black, .5)! : pal.bg;
    Color mix(double t) => Color.lerp(b, cream, t)!;
    bg = b;
    muscle = pal.muscle;
    band = pal.band;
    panel = mix(.09);
    panelHi = mix(.18);
    line = mix(.27);
    prop = mix(.5);
    soft = mix(.84);
    return true;
  }

  static void init() => _ready;

  static void apply(Pal p, {bool black = false}) {
    pal = p;
    Stage.black = black;
    _ready = _set();
  }
}
