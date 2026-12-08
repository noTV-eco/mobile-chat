import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Spacing scale (4 dp grid). Use these instead of one-off paddings.
abstract final class Insets {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Corner radii used across cards, bubbles, inputs and sheets.
abstract final class Radii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pill = 999;
}

/// Durations for implicit animations, so motion feels consistent.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Curve curve = Curves.easeOutCubic;
}

/// App-specific semantic colors that Material's [ColorScheme] has no slot for.
@immutable
class ChatColors extends ThemeExtension<ChatColors> {
  const ChatColors({
    required this.success,
    required this.warning,
    required this.warningContainer,
    required this.outgoingBubble,
    required this.outgoingBorder,
    required this.incomingBubble,
    required this.incomingBorder,
    required this.subtle,
  });

  /// Unlocked encryption, active call.
  final Color success;

  /// Locked encryption, reconnecting.
  final Color warning;
  final Color warningContainer;
  final Color outgoingBubble;
  final Color outgoingBorder;
  final Color incomingBubble;
  final Color incomingBorder;

  /// Low-emphasis fills (date pills, reply quotes, media cards).
  final Color subtle;

  static ChatColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ChatColors>() ??
        (theme.brightness == Brightness.dark
            ? NoemtChatTheme.darkColors
            : NoemtChatTheme.lightColors);
  }

  @override
  ChatColors copyWith({
    Color? success,
    Color? warning,
    Color? warningContainer,
    Color? outgoingBubble,
    Color? outgoingBorder,
    Color? incomingBubble,
    Color? incomingBorder,
    Color? subtle,
  }) {
    return ChatColors(
      success: success ?? this.success,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      outgoingBubble: outgoingBubble ?? this.outgoingBubble,
      outgoingBorder: outgoingBorder ?? this.outgoingBorder,
      incomingBubble: incomingBubble ?? this.incomingBubble,
      incomingBorder: incomingBorder ?? this.incomingBorder,
      subtle: subtle ?? this.subtle,
    );
  }

  @override
  ChatColors lerp(ChatColors? other, double t) {
    if (other == null) return this;
    return ChatColors(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      outgoingBubble: Color.lerp(outgoingBubble, other.outgoingBubble, t)!,
      outgoingBorder: Color.lerp(outgoingBorder, other.outgoingBorder, t)!,
      incomingBubble: Color.lerp(incomingBubble, other.incomingBubble, t)!,
      incomingBorder: Color.lerp(incomingBorder, other.incomingBorder, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
    );
  }
}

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

  static const ChatColors lightColors = ChatColors(
    // Darker shades than the dark-theme accents so small icons/text keep contrast on white.
    success: Color(0xFF047857),
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFEF3C7),
    outgoingBubble: Color(0xFFFFE8EC),
    outgoingBorder: Color(0xFFFFC9D2),
    incomingBubble: panelLight,
    incomingBorder: lineLight,
    subtle: elevatedLight,
  );

  static const ChatColors darkColors = ChatColors(
    success: e2eeUnlocked,
    warning: e2eeGold,
    warningContainer: Color(0xFF3A2A0A),
    outgoingBubble: Color(0xFF3F1820),
    outgoingBorder: Color(0xFF64222F),
    incomingBubble: panelDark,
    incomingBorder: lineDark,
    subtle: elevatedDark,
  );

  static ThemeData light() => _build(
    brightness: Brightness.light,
    background: bgLight,
    panel: panelLight,
    elevated: elevatedLight,
    line: lineLight,
    colors: lightColors,
  );

  static ThemeData dark() => _build(
    brightness: Brightness.dark,
    background: bgDark,
    panel: panelDark,
    elevated: elevatedDark,
    line: lineDark,
    colors: darkColors,
  );

  /// System bar style for [brightness]: transparent bars (edge-to-edge) with
  /// icons that contrast with the app background.
  static SystemUiOverlayStyle overlayStyle(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
    );
  }

  static ThemeData _build({
    required Brightness brightness,
    required Color background,
    required Color panel,
    required Color elevated,
    required Color line,
    required ChatColors colors,
  }) {
    final isDark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
          surface: panel,
        ).copyWith(
          // Keep the brand red as primary; the light tone is darkened for >= 4.5:1 on white.
          primary: isDark ? accent : const Color(0xFFD0183A),
          onPrimary: Colors.white,
          outlineVariant: line,
          surfaceContainerLowest: background,
          surfaceContainerLow: background,
          surfaceContainer: panel,
          surfaceContainerHigh: elevated,
          surfaceContainerHighest: elevated,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      canvasColor: panel,
      dividerColor: line,
      extensions: [colors],
    );
    final text = base.textTheme;

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.md),
      borderSide: BorderSide(color: line),
    );
    const buttonShape = StadiumBorder();
    const buttonMin = Size(64, 48);

    return base.copyWith(
      textTheme: text.copyWith(
        headlineSmall: text.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        bodySmall: text.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
          height: 1.35,
        ),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: panel,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: overlayStyle(brightness),
      ),
      cardTheme: CardThemeData(
        color: panel,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: line),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        selectedColor: scheme.primary,
        selectedTileColor: scheme.primary.withValues(alpha: 0.10),
        iconColor: scheme.onSurfaceVariant,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: elevated,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Insets.lg,
          vertical: 14,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
        errorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: inputBorder.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonMin,
          shape: buttonShape,
          textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonMin,
          shape: buttonShape,
          side: BorderSide(color: line),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      chipTheme: ChipThemeData(
        showCheckmark: false,
        side: BorderSide(color: line),
        backgroundColor: panel,
        selectedColor: scheme.primary.withValues(alpha: isDark ? 0.24 : 0.14),
        labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(0, 48),
          side: BorderSide(color: line),
        ),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: scheme.primary,
        textColor: scheme.onPrimary,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panel,
        modalBackgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.xl),
        ),
        titleTextStyle: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: line),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 400),
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
      ),
      // Predictive back on Android 14+; other platforms keep their defaults.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          TargetPlatform.android: const PredictiveBackPageTransitionsBuilder(),
        },
      ),
    );
  }
}
