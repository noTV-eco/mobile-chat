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

/// One modest radius family. Pills only for counts and indicators.
abstract final class Radii {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 10;
  static const double lg = 12;
  static const double sheet = 16;
  static const double pill = 999;
}

/// Durations for motion that answers a touch.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 220);
  static const Curve curve = Curves.easeOutCubic;
}

/// App colours that Material's [ColorScheme] has no slot for.
@immutable
class ChatColors extends ThemeExtension<ChatColors> {
  const ChatColors({
    required this.ground,
    required this.surface,
    required this.line,
    required this.muted,
    required this.accent,
    required this.accentText,
    required this.own,
    required this.onOwn,
    required this.onOwnMuted,
    required this.selection,
    required this.success,
    required this.warning,
    required this.warningContainer,
  });

  /// Screen background: chat list and timeline.
  final Color ground;

  /// Others' bubbles, search field, quiet fills.
  final Color surface;

  /// 1 px dividers between panes and groups.
  final Color line;

  /// Secondary text and icons.
  final Color muted;

  /// Cobalt: primary actions, own bubbles, selection, unread counts.
  final Color accent;

  /// Cobalt tuned for text and thin marks on the ground.
  final Color accentText;

  /// Own message bubbles.
  final Color own;
  final Color onOwn;
  final Color onOwnMuted;

  /// Selected row / jumped-to message fill.
  final Color selection;

  /// Encryption on, call live.
  final Color success;

  /// Locked encryption, reconnecting.
  final Color warning;
  final Color warningContainer;

  static ChatColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ChatColors>() ??
        (theme.brightness == Brightness.dark
            ? NoemtChatTheme.darkColors
            : NoemtChatTheme.lightColors);
  }

  @override
  ChatColors copyWith({
    Color? ground,
    Color? surface,
    Color? line,
    Color? muted,
    Color? accent,
    Color? accentText,
    Color? own,
    Color? onOwn,
    Color? onOwnMuted,
    Color? selection,
    Color? success,
    Color? warning,
    Color? warningContainer,
  }) {
    return ChatColors(
      ground: ground ?? this.ground,
      surface: surface ?? this.surface,
      line: line ?? this.line,
      muted: muted ?? this.muted,
      accent: accent ?? this.accent,
      accentText: accentText ?? this.accentText,
      own: own ?? this.own,
      onOwn: onOwn ?? this.onOwn,
      onOwnMuted: onOwnMuted ?? this.onOwnMuted,
      selection: selection ?? this.selection,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
    );
  }

  @override
  ChatColors lerp(ChatColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return ChatColors(
      ground: l(ground, other.ground),
      surface: l(surface, other.surface),
      line: l(line, other.line),
      muted: l(muted, other.muted),
      accent: l(accent, other.accent),
      accentText: l(accentText, other.accentText),
      own: l(own, other.own),
      onOwn: l(onOwn, other.onOwn),
      onOwnMuted: l(onOwnMuted, other.onOwnMuted),
      selection: l(selection, other.selection),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      warningContainer: l(warningContainer, other.warningContainer),
    );
  }
}

/// noTV Chat theme: a neutral ground, one cobalt accent, flat bubbles and
/// the platform's own type at a modest scale. Hierarchy comes from size,
/// weight and colour, not from decoration.
class NoemtChatTheme {
  static const Color cobalt = Color(0xFF2A55C9);
  static const Color cobaltDark = Color(0xFF3A62D6);
  static const Color cobaltDarkText = Color(0xFF7096FF);

  static const Color inkLight = Color(0xFF16181D);
  static const Color inkDark = Color(0xFFECEDEF);

  /// Solid person colours for avatar discs (white initial) and sender names.
  /// Muted on purpose: they identify people, they do not decorate.
  static const List<Color> people = [
    Color(0xFFC2410C), // rust
    Color(0xFF0F766E), // teal
    Color(0xFF7E22CE), // purple
    Color(0xFF8A5306), // ochre
    Color(0xFFBE185D), // raspberry
    Color(0xFF3F6212), // olive
    Color(0xFF475569), // slate
  ];

  /// The same people, lighter, for names on dark surfaces.
  static const List<Color> peopleOnDark = [
    Color(0xFFFDA574),
    Color(0xFF5EDBC8),
    Color(0xFFD4A6FF),
    Color(0xFFF7C75E),
    Color(0xFFF79AC6),
    Color(0xFFB5E36A),
    Color(0xFFC6D0DE),
  ];

  static int _slot(String seed, String? hexOverride) {
    final key = (hexOverride != null && hexOverride.isNotEmpty)
        ? hexOverride.toLowerCase()
        : seed;
    var hash = 0;
    for (final unit in key.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    return hash % people.length;
  }

  /// Avatar disc colour for a person or room. A server-sent colour only picks
  /// the slot, so every colour stays inside the app's set.
  static Color senderColor(String seed, {String? hexOverride}) =>
      people[_slot(seed, hexOverride)];

  /// [senderColor] as text on the current background.
  static Color senderTextColor(
    Brightness brightness,
    String seed, {
    String? hexOverride,
  }) => brightness == Brightness.dark
      ? peopleOnDark[_slot(seed, hexOverride)]
      : people[_slot(seed, hexOverride)];

  static const ChatColors lightColors = ChatColors(
    ground: Color(0xFFFFFFFF),
    surface: Color(0xFFF1F2F4),
    line: Color(0xFFE3E5E8),
    muted: Color(0xFF5D626C),
    accent: cobalt,
    accentText: cobalt,
    own: cobalt,
    onOwn: Colors.white,
    onOwnMuted: Color(0xD9FFFFFF),
    selection: Color(0xFFE6ECFA),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFDF1E3),
  );

  static const ChatColors darkColors = ChatColors(
    ground: Color(0xFF18181A),
    surface: Color(0xFF26272A),
    line: Color(0xFF34353A),
    muted: Color(0xFFA3A7AF),
    accent: cobaltDark,
    accentText: cobaltDarkText,
    own: cobaltDark,
    onOwn: Colors.white,
    onOwnMuted: Color(0xD9FFFFFF),
    selection: Color(0xFF242C42),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF3A2E14),
  );

  static ThemeData light() => _build(Brightness.light, lightColors);

  static ThemeData dark() => _build(Brightness.dark, darkColors);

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

  static ColorScheme _scheme(Brightness b, ChatColors c) {
    final dark = b == Brightness.dark;
    final ink = dark ? inkDark : inkLight;
    return ColorScheme(
      brightness: b,
      primary: c.accentText,
      onPrimary: dark ? const Color(0xFF0E1630) : Colors.white,
      primaryContainer: c.selection,
      onPrimaryContainer: ink,
      secondary: c.accentText,
      onSecondary: dark ? const Color(0xFF0E1630) : Colors.white,
      secondaryContainer: c.selection,
      onSecondaryContainer: ink,
      tertiary: c.success,
      onTertiary: dark ? const Color(0xFF0B2414) : Colors.white,
      error: dark ? const Color(0xFFFF8A80) : const Color(0xFFC62828),
      onError: dark ? const Color(0xFF3B0907) : Colors.white,
      errorContainer: dark ? const Color(0xFF3D1F1D) : const Color(0xFFFCE8E6),
      onErrorContainer: dark
          ? const Color(0xFFFFDAD6)
          : const Color(0xFF5F1411),
      surface: c.ground,
      onSurface: ink,
      onSurfaceVariant: c.muted,
      surfaceDim: c.surface,
      surfaceBright: c.ground,
      surfaceContainerLowest: c.ground,
      surfaceContainerLow: c.ground,
      surfaceContainer: c.surface,
      surfaceContainerHigh: c.surface,
      surfaceContainerHighest: dark
          ? const Color(0xFF303135)
          : const Color(0xFFE8EAED),
      outline: dark ? const Color(0xFF5B5E66) : const Color(0xFFB9BDC4),
      outlineVariant: c.line,
      shadow: Colors.black,
      scrim: Colors.black,
      inverseSurface: dark ? inkDark : const Color(0xFF23252B),
      onInverseSurface: dark ? inkLight : inkDark,
      inversePrimary: dark ? cobalt : cobaltDarkText,
      surfaceTint: Colors.transparent,
    );
  }

  static ThemeData _build(Brightness brightness, ChatColors c) {
    final dark = brightness == Brightness.dark;
    final scheme = _scheme(brightness, c);
    final base = ThemeData(useMaterial3: true, brightness: brightness);
    final t = base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    );
    // Modest scale: 12 / 14 / 16 / 20 / 28, weights 400 / 500 / 600.
    final text = t.copyWith(
      headlineMedium: t.headlineMedium?.copyWith(
        fontSize: 28,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      headlineSmall: t.headlineSmall?.copyWith(
        fontSize: 24,
        height: 1.2,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      titleLarge: t.titleLarge?.copyWith(
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      titleMedium: t.titleMedium?.copyWith(
        fontSize: 16,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      titleSmall: t.titleSmall?.copyWith(
        fontSize: 14,
        height: 1.3,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      bodyLarge: t.bodyLarge?.copyWith(
        fontSize: 16,
        height: 1.4,
        letterSpacing: 0,
      ),
      bodyMedium: t.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.4,
        letterSpacing: 0,
      ),
      bodySmall: t.bodySmall?.copyWith(
        fontSize: 12,
        height: 1.35,
        letterSpacing: 0,
        color: c.muted,
      ),
      labelLarge: t.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      ),
      labelMedium: t.labelMedium?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
      ),
      labelSmall: t.labelSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
      ),
    );

    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.md),
      borderSide: BorderSide.none,
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.md),
    );
    const buttonMin = Size(64, 48);
    final buttonText = text.labelLarge?.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w600,
    );

    return base.copyWith(
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: c.ground,
      canvasColor: c.ground,
      dividerColor: c.line,
      extensions: [c],
      iconTheme: IconThemeData(color: scheme.onSurface, size: 24),
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: c.ground,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        systemOverlayStyle: overlayStyle(brightness),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        iconColor: c.muted,
        textColor: scheme.onSurface,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall,
        selectedColor: c.accentText,
        selectedTileColor: c.selection,
        minVerticalPadding: Insets.sm,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Insets.lg,
          vertical: 14,
        ),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        disabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: c.accentText, width: 1.5),
        ),
        errorBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: fieldBorder.copyWith(
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        labelStyle: text.bodyLarge?.copyWith(color: c.muted),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: c.accentText),
        hintStyle: text.bodyLarge?.copyWith(color: c.muted),
        helperStyle: text.bodySmall,
        helperMaxLines: 3,
        prefixIconColor: c.muted,
        suffixIconColor: c.muted,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonMin,
          padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
          shape: buttonShape,
          textStyle: buttonText,
          backgroundColor: c.accent,
          foregroundColor: Colors.white,
          disabledBackgroundColor: c.surface,
          disabledForegroundColor: c.muted,
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonMin,
          padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
          shape: buttonShape,
          side: BorderSide(color: scheme.outline),
          foregroundColor: scheme.onSurface,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: Insets.md),
          foregroundColor: c.accentText,
          textStyle: buttonText,
          shape: buttonShape,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: scheme.onSurface,
          minimumSize: const Size(48, 48),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const CircleBorder(),
      ),
      chipTheme: ChipThemeData(
        showCheckmark: false,
        backgroundColor: c.surface,
        selectedColor: c.accent,
        side: BorderSide.none,
        labelStyle: text.labelLarge,
        secondaryLabelStyle: text.labelLarge?.copyWith(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(0, 44),
          side: BorderSide(color: c.line),
          shape: buttonShape,
          selectedBackgroundColor: c.selection,
          selectedForegroundColor: c.accentText,
          foregroundColor: scheme.onSurface,
          textStyle: text.labelLarge,
        ),
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: c.accent,
        textColor: Colors.white,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accentText,
        linearTrackColor: c.surface,
        circularTrackColor: Colors.transparent,
        linearMinHeight: 2,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : c.muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accent : c.surface,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? c.accent : scheme.outline,
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(c.muted.withValues(alpha: 0.4)),
        thickness: const WidgetStatePropertyAll(3),
        radius: const Radius.circular(2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.ground,
        modalBackgroundColor: c.ground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        dragHandleSize: const Size(32, 4),
        modalBarrierColor: Colors.black.withValues(alpha: dark ? 0.6 : 0.32),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(Radii.sheet),
          ),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.ground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sheet),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.muted),
        barrierColor: Colors.black.withValues(alpha: dark ? 0.6 : 0.32),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        actionTextColor: dark ? cobalt : cobaltDarkText,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dark ? c.surface : c.ground,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        textStyle: text.bodyLarge,
        labelTextStyle: WidgetStatePropertyAll(text.bodyLarge),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: c.line),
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
