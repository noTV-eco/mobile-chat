import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';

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

/// Corner radii from the M3E shape scale.
abstract final class Radii {
  static const double xs = M3eShape.extraSmall;
  static const double sm = M3eShape.small;
  static const double md = M3eShape.medium;
  static const double lg = M3eShape.largeIncreased;
  static const double sheet = M3eShape.extraLarge;
  static const double pill = M3eShape.full;
}

/// Durations for motion that answers a touch.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 220);
  static const Curve curve = M3eMotion.emphasized;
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

  /// App accent: the seed until the account has a theme.
  static const Color accentSeed = cobalt;

  static AccountTheme get _fallback => AccountTheme.fallback.copyWith(seed: accentSeed);

  /// Chat roles derived from the M3E colour scheme (own bubbles = primary, others = surface container).
  static ChatColors colorsFor(ColorScheme cs) {
    final dark = cs.brightness == Brightness.dark;
    return ChatColors(
      ground: cs.surface,
      surface: cs.surfaceContainerLow,
      line: cs.outlineVariant,
      muted: cs.onSurfaceVariant,
      accent: cs.primary,
      accentText: cs.primary,
      own: cs.primary,
      onOwn: cs.onPrimary,
      onOwnMuted: cs.onPrimary.withValues(alpha: 0.85),
      selection: cs.secondaryContainer,
      success: dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
      warning: dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
      warningContainer: dark ? const Color(0xFF3A2E14) : const Color(0xFFFDF1E3),
    );
  }

  static final ChatColors lightColors = colorsFor(light().colorScheme);
  static final ChatColors darkColors = colorsFor(dark().colorScheme);

  static final Map<ThemeData, ThemeData> _withColors = Map.identity();

  /// Material 3 Expressive theme for the account theme (fallback: the cobalt accent).
  static ThemeData light([AccountTheme? t]) => _build(t ?? _fallback, Brightness.light);

  static ThemeData dark([AccountTheme? t]) => _build(t ?? _fallback, Brightness.dark);

  static ThemeData _build(AccountTheme t, Brightness b) {
    final base = NoemtM3e.theme(t, b);
    final hit = _withColors[base];
    if (hit != null) return hit;
    if (_withColors.length > 16) _withColors.clear();
    return _withColors[base] = base.copyWith(extensions: [colorsFor(base.colorScheme)]);
  }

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
}
