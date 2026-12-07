import 'package:material_ui/material_ui.dart';

class NoemtChatTheme {
  static const Color bgDark = Color(0xFF0E1015);
  static const Color panelDark = Color(0xFF161920);
  static const Color elevatedDark = Color(0xFF1E222C);
  static const Color lineDark = Color(0xFF272B35);
  static const Color accent = Color(0xFFFF3B55);

  static const Color bgLight = Color(0xFFF4F5F7);
  static const Color panelLight = Color(0xFFFFFFFF);
  static const Color elevatedLight = Color(0xFFF0F2F6);
  static const Color lineLight = Color(0xFFE1E3E8);

  static const Color whatsappGreen = Color(0xFF25D366);
  static const Color channelBlue = Color(0xFF3B82F6);
  static const Color groupPurple = Color(0xFF8B5CF6);
  static const Color e2eeGold = Color(0xFFF59E0B);
  static const Color e2eeUnlocked = Color(0xFF10B981);

  static const List<Color> senderPalette = [
    Color(0xFFFF6B81),
    Color(0xFF38BDF8),
    Color(0xFF34D399),
    Color(0xFFFBBF24),
    Color(0xFFA78BFA),
    Color(0xFFFB7185),
    Color(0xFF2DD4BF),
    Color(0xFFFB923C),
  ];

  static Color senderColor(String seed, {String? hexOverride}) {
    if (hexOverride != null && hexOverride.isNotEmpty) {
      final clean = hexOverride.replaceFirst('#', '');
      final parsed = int.tryParse(clean, radix: 16);
      if (parsed != null) {
        return Color(clean.length == 6 ? (0xFF000000 | parsed) : parsed);
      }
    }
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    return senderPalette[hash % senderPalette.length];
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: bgLight,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.light,
        surface: panelLight,
      ),
      dividerColor: lineLight,
      cardTheme: CardThemeData(
        color: panelLight,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: lineLight),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevatedLight,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lineLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lineLight),
        ),
      ),
    );
  }

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgDark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.dark,
        surface: panelDark,
      ),
      dividerColor: lineDark,
      cardTheme: CardThemeData(
        color: panelDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: lineDark),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevatedDark,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lineDark),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lineDark),
        ),
      ),
    );
  }
}
