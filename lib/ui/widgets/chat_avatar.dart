import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/chat_models.dart';
import '../../theme.dart';

/// Flat avatar: a photo, or a solid disc in the person's colour with a white
/// initial. The shape says what the chat is: people are circles, groups and
/// channels are rounded squares. Bridged chats carry a small swap badge.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({
    super.key,
    required this.title,
    required this.seed,
    this.imageUrl,
    this.headers,
    this.radius = 22,
    this.kind,
    this.showBadge = false,
    this.ringColor,
  });

  final String title;
  final String seed;
  final String? imageUrl;
  final Map<String, String>? headers;
  final double radius;
  final ChatKind? kind;
  final bool showBadge;

  /// Thin ring around the avatar (typing, live call). Null hides it.
  final Color? ringColor;

  /// Up to two initials. Uses grapheme clusters so names starting with an
  /// emoji or a combined character are not cut in half.
  static String initialsFor(String title) {
    final parts = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    String first(String s) => s.characters.first.toUpperCase();
    if (parts.length == 1) return first(parts.first);
    return '${first(parts[0])}${first(parts[1])}';
  }

  bool get _square => kind == ChatKind.group || kind == ChatKind.channel;

  ShapeBorder _shape(double size) => _square
      ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(size * 0.28))
      : const CircleBorder();

  Widget _fallback(Color color) {
    final initials = initialsFor(title);
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: ShapeDecoration(color: color, shape: _shape(radius * 2)),
      child: Text(
        initials,
        maxLines: 1,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w500,
          fontSize: radius * (initials.length > 1 ? 0.66 : 0.8),
          height: 1,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = NoemtChatTheme.senderColor(seed);
    final ground = ChatColors.of(context).ground;
    final size = radius * 2;
    Widget avatar = (imageUrl != null && imageUrl!.isNotEmpty)
        ? ClipPath(
            clipper: ShapeBorderClipper(shape: _shape(size)),
            child: SizedBox(
              width: size,
              height: size,
              child: CachedNetworkImage(
                imageUrl: imageUrl!,
                httpHeaders: headers,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 120),
                memCacheWidth: (size * 3).round(),
                placeholder: (_, _) => _fallback(color),
                errorWidget: (_, _, _) => _fallback(color),
              ),
            ),
          )
        : _fallback(color);

    if (ringColor != null) {
      avatar = Container(
        padding: const EdgeInsets.all(2),
        decoration: ShapeDecoration(
          color: ground,
          shape: _square
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(size * 0.28 + 3),
                  side: BorderSide(
                    color: ringColor!,
                    width: 2,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                )
              : CircleBorder(
                  side: BorderSide(
                    color: ringColor!,
                    width: 2,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                ),
        ),
        child: avatar,
      );
    }

    if (!showBadge || kind != ChatKind.wa) {
      return ExcludeSemantics(child: avatar);
    }

    final badge = (radius * 0.62).clamp(14.0, 22.0);
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: badge + 4,
              height: badge + 4,
              decoration: BoxDecoration(color: ground, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Container(
                width: badge,
                height: badge,
                decoration: const BoxDecoration(
                  color: Color(0xFF5D626C),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.swap_horiz_rounded,
                  size: badge * 0.7,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
