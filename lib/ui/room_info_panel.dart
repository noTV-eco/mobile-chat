import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../crypto/chat_e2ee.dart';
import '../i18n/chat_l10n.dart';
import '../models/chat_models.dart';
import '../theme.dart';
import 'widgets/chat_avatar.dart';
import 'widgets/state_views.dart';

class RoomInfoPanel extends StatelessWidget {
  const RoomInfoPanel({
    super.key,
    required this.chat,
    required this.messages,
    required this.info,
    required this.loadingInfo,
    required this.e2ee,
    required this.authHeaders,
    required this.l10n,
    required this.onClose,
    required this.onTogglePin,
    required this.onToggleArchive,
    required this.onRename,
    required this.onMarkRead,
    required this.onConfigureE2ee,
    required this.onLockE2ee,
    required this.onClearE2ee,
    required this.onCallAction,
    this.encryption = const E2eeStatus(),
    this.activeTopicId = 0,
    this.onSelectTopic,
    this.onOpenPhoto,
    this.origin = kChatOrigin,
  });

  final E2eeStatus encryption;
  final ChatDialog chat;
  final List<ChatMessage> messages;
  final ChatInfoBundle info;
  final bool loadingInfo;
  final ChatE2eeService e2ee;
  final Map<String, String> authHeaders;
  final ChatL10n l10n;
  final VoidCallback? onClose;
  final VoidCallback onTogglePin;
  final VoidCallback onToggleArchive;
  final VoidCallback onRename;
  final VoidCallback onMarkRead;
  final VoidCallback onConfigureE2ee;
  final VoidCallback onLockE2ee;
  final VoidCallback onClearE2ee;
  final Future<void> Function(String action, {bool? muted}) onCallAction;
  final int activeTopicId;
  final ValueChanged<int>? onSelectTopic;
  final void Function(ChatMessage msg)? onOpenPhoto;
  final String origin;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chatColors = ChatColors.of(context);
    final unlocked = encryption.enabled;
    final photos = messages
        .where((m) => m.mediaType == 'photo')
        .toList()
        .reversed
        .take(12)
        .toList();
    final call = info.call;
    final online = info.members.where((m) => m.online).length;

    return Material(
      color: chatColors.ground,
      child: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Insets.lg + 4,
                  Insets.xs,
                  Insets.xs,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.t('room_details'),
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                    ),
                    if (onClose != null)
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        tooltip: l10n.t('close'),
                        onPressed: onClose,
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    Insets.lg,
                    Insets.sm,
                    Insets.lg,
                    Insets.xl,
                  ),
                  children: [
                    // Who this is: avatar, name, kind, description.
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: Insets.lg),
                      child: Column(
                        children: [
                          ChatAvatar(
                            title: chat.title,
                            seed: chat.key,
                            imageUrl: chat.avatarUrl(origin: origin),
                            headers: authHeaders,
                            radius: 40,
                            kind: chat.kind,
                            showBadge: true,
                            ringColor: call.active ? chatColors.success : null,
                          ),
                          const SizedBox(height: Insets.md),
                          Text(
                            chat.title,
                            textAlign: TextAlign.center,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: Insets.xxs),
                          Text(
                            _subtitle(),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: chatColors.muted,
                            ),
                          ),
                          if (info.description.isNotEmpty) ...[
                            const SizedBox(height: Insets.md),
                            Text(
                              info.description,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Insets.sm),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _QuickAction(
                            icon: chat.pinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            label: chat.pinned
                                ? l10n.t('unpin')
                                : l10n.t('pin'),
                            active: chat.pinned,
                            onTap: onTogglePin,
                          ),
                        ),
                        Expanded(
                          child: _QuickAction(
                            icon: chat.archived
                                ? Icons.unarchive_rounded
                                : Icons.archive_outlined,
                            label: chat.archived
                                ? l10n.t('unarchive')
                                : l10n.t('archive'),
                            active: chat.archived,
                            onTap: onToggleArchive,
                          ),
                        ),
                        Expanded(
                          child: _QuickAction(
                            icon: Icons.edit_outlined,
                            label: l10n.t('rename'),
                            onTap: onRename,
                          ),
                        ),
                        Expanded(
                          child: _QuickAction(
                            icon: Icons.done_all_rounded,
                            label: l10n.t('mark_read'),
                            onTap: onMarkRead,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Insets.lg),
                    // Call / group voice chat
                    if (chat.supportsGroupCall) ...[
                      _InfoCard(
                        icon: call.active
                            ? Icons.graphic_eq_rounded
                            : Icons.call_rounded,
                        tint: call.active
                            ? chatColors.success
                            : chatColors.muted,
                        title: chat.kind == ChatKind.group
                            ? l10n.t('voice_chat')
                            : l10n.t('voice_call'),
                        subtitle: call.active
                            ? '${l10n.t('call_active')}${call.participantsCount > 0 ? ', ${call.participantsCount} ${l10n.t('call_participants')}' : ''}'
                            : l10n.t('call_idle'),
                        actions: [
                          if (!call.active)
                            OutlinedButton.icon(
                              onPressed: () => onCallAction('start'),
                              icon: const Icon(Icons.add_call, size: 18),
                              label: Text(l10n.t('call_start')),
                            )
                          else ...[
                            if (!call.joined)
                              FilledButton.icon(
                                onPressed: () => onCallAction('join'),
                                icon: const Icon(Icons.call_rounded, size: 18),
                                label: Text(l10n.t('call_join')),
                              )
                            else ...[
                              OutlinedButton.icon(
                                onPressed: () =>
                                    onCallAction('mute', muted: !call.muted),
                                icon: Icon(
                                  call.muted
                                      ? Icons.mic_off_rounded
                                      : Icons.mic_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  call.muted
                                      ? l10n.t('call_unmute')
                                      : l10n.t('call_mute'),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => onCallAction('leave'),
                                icon: const Icon(
                                  Icons.call_end_rounded,
                                  size: 18,
                                ),
                                label: Text(l10n.t('call_leave')),
                              ),
                            ],
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: scheme.error,
                              ),
                              onPressed: () async {
                                final ok = await confirmAction(
                                  context,
                                  icon: Icons.call_end_rounded,
                                  title: l10n.t('call_end'),
                                  message: l10n.t('call_end_confirm'),
                                  confirmLabel: l10n.t('call_end'),
                                  cancelLabel: l10n.t('cancel'),
                                  destructive: true,
                                );
                                if (ok) await onCallAction('end');
                              },
                              icon: const Icon(
                                Icons.stop_circle_outlined,
                                size: 18,
                              ),
                              label: Text(l10n.t('call_end')),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: Insets.md),
                    ],
                    // End-to-end encryption
                    _InfoCard(
                      icon: unlocked
                          ? Icons.lock_rounded
                          : Icons.lock_open_rounded,
                      tint: unlocked ? chatColors.success : chatColors.warning,
                      title: l10n.t('e2ee_title'),
                      subtitle: l10n.t(unlocked ? 'e2ee_on' : 'e2ee_off'),
                      actions: [
                        OutlinedButton.icon(
                          onPressed: onConfigureE2ee,
                          icon: Icon(
                            unlocked ? Icons.key_rounded : Icons.lock_rounded,
                            size: 18,
                          ),
                          label: Text(
                            unlocked
                                ? l10n.t('e2ee_set_key')
                                : l10n.t('e2ee_unlock'),
                          ),
                        ),
                      ],
                    ),
                    // Forum topics
                    if (info.topics.isNotEmpty && onSelectTopic != null) ...[
                      SectionHeading(
                        l10n.t('forum_topics'),
                        padding: const EdgeInsets.fromLTRB(
                          Insets.xs,
                          Insets.xl,
                          Insets.xs,
                          Insets.sm,
                        ),
                      ),
                      _Group(
                        children: [
                          _Row(
                            leading: Icon(
                              Icons.forum_rounded,
                              size: 20,
                              color: scheme.primary,
                            ),
                            title: l10n.t('all_topics'),
                            selected: activeTopicId == 0,
                            onTap: () => onSelectTopic!(0),
                          ),
                          for (final topic in info.topics)
                            _Row(
                              leading: Text(
                                topic.iconEmoji.isNotEmpty
                                    ? topic.iconEmoji
                                    : '#',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.primary,
                                ),
                              ),
                              title: topic.title,
                              trailing: topic.unreadCount > 0
                                  ? Badge(label: Text('${topic.unreadCount}'))
                                  : null,
                              selected: activeTopicId == topic.id,
                              onTap: () => onSelectTopic!(topic.id),
                            ),
                        ],
                      ),
                    ],
                    // Members
                    if (chat.kind == ChatKind.group ||
                        chat.kind == ChatKind.channel) ...[
                      SectionHeading(
                        l10n.t('members'),
                        padding: const EdgeInsets.fromLTRB(
                          Insets.xs,
                          Insets.xl,
                          Insets.xs,
                          Insets.sm,
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (loadingInfo)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else if (online > 0)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: chatColors.success,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: Insets.xs + 2),
                                  Text(
                                    l10n
                                        .t('members_online')
                                        .replaceAll('{n}', '$online'),
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(color: chatColors.success),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      if (info.members.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Insets.xs,
                          ),
                          child: Text(
                            l10n.t('no_members'),
                            style: theme.textTheme.bodySmall,
                          ),
                        )
                      else
                        _Group(
                          children: [
                            for (final m in info.members.take(30))
                              _Row(
                                leading: _PresenceAvatar(
                                  member: m,
                                  origin: origin,
                                  headers: authHeaders,
                                ),
                                title: m.name,
                                subtitle: m.username.isNotEmpty
                                    ? '@${m.username}'
                                    : null,
                                trailing: m.role != 'member' || m.bot
                                    ? _RolePill(
                                        label: m.bot
                                            ? l10n.t('bot')
                                            : (m.role == 'owner'
                                                  ? l10n.t('owner')
                                                  : l10n.t('admin')),
                                      )
                                    : null,
                              ),
                          ],
                        ),
                    ],
                    // Shared photos
                    if (photos.isNotEmpty) ...[
                      SectionHeading(
                        l10n.t('shared_photos'),
                        padding: const EdgeInsets.fromLTRB(
                          Insets.xs,
                          Insets.xl,
                          Insets.xs,
                          Insets.sm,
                        ),
                      ),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: photos.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 6,
                              crossAxisSpacing: 6,
                            ),
                        itemBuilder: (_, i) {
                          final m = photos[i];
                          return InkWell(
                            onTap: onOpenPhoto == null
                                ? null
                                : () => onOpenPhoto!(m),
                            borderRadius: BorderRadius.circular(Radii.sm),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(Radii.sm),
                              child: CachedNetworkImage(
                                imageUrl: m.mediaUrl(
                                  chat.chatId,
                                  thumb: true,
                                  origin: origin,
                                ),
                                httpHeaders: authHeaders,
                                fit: BoxFit.cover,
                                placeholder: (_, _) =>
                                    ColoredBox(color: chatColors.surface),
                                errorWidget: (_, _, _) => ColoredBox(
                                  color: chatColors.surface,
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    size: 20,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: Insets.xl),
                    _Group(
                      children: [
                        _Row(
                          leading: Icon(
                            Icons.fingerprint_rounded,
                            size: 22,
                            color: scheme.onSurfaceVariant,
                          ),
                          title: l10n.t('conversation_id'),
                          subtitle: _idLabel,
                          trailing: IconButton(
                            tooltip: l10n.t('copy_id'),
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: _idLabel),
                              );
                              HapticFeedback.selectionClick();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(content: Text(l10n.t('copied'))),
                                );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String get _idLabel => chat.threadId > 0
      ? '${chat.chatId}, ${l10n.t('topic')} ${chat.threadId}'
      : chat.chatId;

  String _subtitle() {
    final count = info.membersCount > 0 ? info.membersCount : chat.membersCount;
    return switch (chat.kind) {
      ChatKind.wa => l10n.t('wa_bridge'),
      ChatKind.dm => l10n.t('direct_message'),
      ChatKind.channel =>
        count > 0
            ? '${l10n.t('channel')}, $count ${l10n.t('subscribers_count')}'
            : l10n.t('channel'),
      ChatKind.group =>
        count > 0
            ? '${chat.isForum ? l10n.t('forum') : l10n.t('group')}, $count ${l10n.t('members_count')}'
            : (chat.isForum ? l10n.t('forum') : l10n.t('group')),
    };
  }
}

/// Icon in a quiet circle with a caption, used for the four room shortcuts.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ChatColors.of(context);
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Insets.xs),
          child: Column(
            children: [
              AnimatedContainer(
                duration: Motion.fast,
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? colors.accent : colors.surface,
                ),
                child: Icon(
                  icon,
                  size: 22,
                  color: active ? Colors.white : theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: Insets.xs + 2),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A block on the surface colour: icon, title, status line and actions.
class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.tint,
    required this.title,
    required this.subtitle,
    required this.actions,
  });

  final IconData icon;
  final Color tint;
  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ChatColors.of(context);
    return Container(
      padding: const EdgeInsets.all(Insets.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 22, color: tint),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: Insets.md),
            Wrap(spacing: Insets.sm, runSpacing: Insets.sm, children: actions),
          ],
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(children: children);
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.selected = false,
    this.onTap,
  });

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ChatColors.of(context);
    return Material(
      color: selected ? colors.selection : Colors.transparent,
      borderRadius: BorderRadius.circular(Radii.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Insets.xs,
              vertical: Insets.xs + 2,
            ),
            child: Row(
              children: [
                SizedBox(width: 40, child: Center(child: leading)),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: selected
                              ? colors.accentText
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: Insets.sm),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PresenceAvatar extends StatelessWidget {
  const _PresenceAvatar({
    required this.member,
    required this.origin,
    required this.headers,
  });

  final GroupMember member;
  final String origin;
  final Map<String, String> headers;

  @override
  Widget build(BuildContext context) {
    final colors = ChatColors.of(context);
    final avatar = ChatAvatar(
      title: member.name,
      seed: member.id,
      imageUrl: member.id.isNotEmpty
          ? '$origin/api/avatar/${Uri.encodeComponent(member.id)}'
          : null,
      headers: headers,
      radius: 20,
    );
    if (!member.online) return avatar;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(
              color: colors.success,
              shape: BoxShape.circle,
              border: Border.all(color: colors.ground, width: 2.5),
            ),
          ),
        ),
      ],
    );
  }
}

class _RolePill extends StatelessWidget {
  const _RolePill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.labelMedium?.copyWith(
        color: ChatColors.of(context).muted,
      ),
    );
  }
}
