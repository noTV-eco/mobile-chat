import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/chat_models.dart';
import '../../theme.dart';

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
  });

  final String title;
  final String seed;
  final String? imageUrl;
  final Map<String, String>? headers;
  final double radius;
  final ChatKind? kind;
  final bool showBadge;

  /// Up to two initials. Uses grapheme clusters so names starting with an
  /// emoji or a combined character are not cut in half.
  String get _initials => initialsFor(title);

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

  Widget _fallback(Color bg) => CircleAvatar(
    radius: radius,
    backgroundColor: bg.withValues(alpha: 0.2),
    foregroundColor: bg,
    child: Text(
      _initials,
      style: TextStyle(fontWeight: FontWeight.w700, fontSize: radius * 0.68),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final color = NoemtChatTheme.senderColor(seed);
    final avatar = (imageUrl != null && imageUrl!.isNotEmpty)
        ? ClipOval(
            child: SizedBox(
              width: radius * 2,
              height: radius * 2,
              child: CachedNetworkImage(
                imageUrl: imageUrl!,
                httpHeaders: headers,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                memCacheWidth: (radius * 2 * 3).round(),
                placeholder: (_, _) => _fallback(color),
                errorWidget: (_, _, _) => _fallback(color),
              ),
            ),
          )
        : _fallback(color);

    if (!showBadge || kind == null || kind == ChatKind.dm) {
      return ExcludeSemantics(child: avatar);
    }

    final (IconData icon, Color badgeColor) = switch (kind!) {
      ChatKind.wa => (Icons.chat_bubble, NoemtChatTheme.whatsappGreen),
      ChatKind.group => (Icons.groups, NoemtChatTheme.groupPurple),
      ChatKind.channel => (Icons.campaign, NoemtChatTheme.channelBlue),
      ChatKind.dm => (Icons.person, color),
    };

    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.surface,
                  width: 1.5,
                ),
              ),
              child: Icon(icon, size: radius * 0.48, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
