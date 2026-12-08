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
    final chatColors = ChatColors.of(context);
    final unlocked = encryption.enabled;
    final photos = messages
        .where((m) => m.mediaType == 'photo')
        .toList()
        .reversed
        .take(12)
        .toList();
    final call = info.call;

    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Insets.lg,
              Insets.xs,
              Insets.xs,
              Insets.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.t('room_details'),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (onClose != null)
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: l10n.t('close'),
                    onPressed: onClose,
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(Insets.lg),
              children: [
                Column(
                  children: [
                    ChatAvatar(
                      title: chat.title,
                      seed: chat.key,
                      imageUrl: chat.avatarUrl(origin: origin),
                      headers: authHeaders,
                      radius: 40,
                      kind: chat.kind,
                      showBadge: true,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      chat.title,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(_subtitle(), style: theme.textTheme.bodySmall),
                    if (info.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        info.description,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ActionChip(
                      avatar: Icon(
                        chat.pinned ? Icons.push_pin : Icons.push_pin_outlined,
                        size: 16,
                      ),
                      label: Text(
                        chat.pinned ? l10n.t('unpin') : l10n.t('pin'),
                      ),
                      onPressed: onTogglePin,
                    ),
                    ActionChip(
                      avatar: Icon(
                        chat.archived
                            ? Icons.unarchive
                            : Icons.archive_outlined,
                        size: 16,
                      ),
                      label: Text(
                        chat.archived ? l10n.t('unarchive') : l10n.t('archive'),
                      ),
                      onPressed: onToggleArchive,
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.edit_outlined, size: 16),
                      label: Text(l10n.t('rename')),
                      onPressed: onRename,
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.done_all, size: 16),
                      label: Text(l10n.t('mark_read')),
                      onPressed: onMarkRead,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Call / Group Voice Chat Card
                if (chat.supportsGroupCall)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                call.active
                                    ? Icons.spatial_audio_off
                                    : Icons.call_outlined,
                                size: 18,
                                color: call.active
                                    ? chatColors.success
                                    : theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  chat.kind == ChatKind.group
                                      ? l10n.t('voice_chat')
                                      : l10n.t('voice_call'),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            call.active
                                ? '${l10n.t('call_active')}${call.participantsCount > 0 ? ' · ${call.participantsCount} ${l10n.t('call_participants')}' : ''}'
                                : l10n.t('call_idle'),
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (!call.active)
                                FilledButton.tonalIcon(
                                  onPressed: () => onCallAction('start'),
                                  icon: const Icon(Icons.add_call, size: 16),
                                  label: Text(l10n.t('call_start')),
                                )
                              else ...[
                                if (!call.joined)
                                  FilledButton.icon(
                                    onPressed: () => onCallAction('join'),
                                    icon: const Icon(Icons.call, size: 16),
                                    label: Text(l10n.t('call_join')),
                                  )
                                else ...[
                                  OutlinedButton.icon(
                                    onPressed: () => onCallAction(
                                      'mute',
                                      muted: !call.muted,
                                    ),
                                    icon: Icon(
                                      call.muted ? Icons.mic_off : Icons.mic,
                                      size: 16,
                                    ),
                                    label: Text(
                                      call.muted
                                          ? l10n.t('call_unmute')
                                          : l10n.t('call_mute'),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => onCallAction('leave'),
                                    icon: const Icon(Icons.call_end, size: 16),
                                    label: Text(l10n.t('call_leave')),
                                  ),
                                ],
                                TextButton.icon(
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
                                  icon: Icon(
                                    Icons.stop_circle_outlined,
                                    size: 16,
                                    color: theme.colorScheme.error,
                                  ),
                                  label: Text(
                                    l10n.t('call_end'),
                                    style: TextStyle(
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                // E2EE Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              unlocked
                                  ? Icons.lock_open_rounded
                                  : Icons.lock_outline_rounded,
                              size: 18,
                              color: unlocked
                                  ? chatColors.success
                                  : chatColors.warning,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n.t('e2ee_title'),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.t(encryption.enabled ? 'e2ee_on' : 'e2ee_off'),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: onConfigureE2ee,
                              icon: Icon(
                                unlocked ? Icons.key : Icons.lock_open,
                                size: 16,
                              ),
                              label: Text(
                                unlocked
                                    ? l10n.t('e2ee_set_key')
                                    : l10n.t('e2ee_unlock'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Forum topics
                if (info.topics.isNotEmpty && onSelectTopic != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    l10n.t('forum_topics'),
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.forum_outlined, size: 18),
                          title: Text(l10n.t('all_topics')),
                          selected: activeTopicId == 0,
                          onTap: () => onSelectTopic!(0),
                        ),
                        for (final topic in info.topics)
                          ListTile(
                            dense: true,
                            leading: Text(
                              topic.iconEmoji.isNotEmpty
                                  ? topic.iconEmoji
                                  : '#',
                              style: const TextStyle(fontSize: 16),
                            ),
                            title: Text(
                              topic.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: topic.unreadCount > 0
                                ? Badge(label: Text('${topic.unreadCount}'))
                                : null,
                            selected: activeTopicId == topic.id,
                            onTap: () => onSelectTopic!(topic.id),
                          ),
                      ],
                    ),
                  ),
                ],
                // Members
                if (chat.kind == ChatKind.group ||
                    chat.kind == ChatKind.channel) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text(
                        l10n.t('members'),
                        style: theme.textTheme.labelLarge,
                      ),
                      const SizedBox(width: 6),
                      if (loadingInfo)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (info.members.isEmpty)
                    Text(l10n.t('no_members'), style: theme.textTheme.bodySmall)
                  else
                    Card(
                      child: Column(
                        children: [
                          for (final m in info.members.take(30))
                            ListTile(
                              dense: true,
                              leading: ChatAvatar(
                                title: m.name,
                                seed: m.id,
                                imageUrl: m.id.isNotEmpty
                                    ? '$origin/api/avatar/${Uri.encodeComponent(m.id)}'
                                    : null,
                                headers: authHeaders,
                                radius: 18,
                              ),
                              title: Text(
                                m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: m.username.isNotEmpty
                                  ? Text('@${m.username}')
                                  : null,
                              trailing: m.role != 'member' || m.bot
                                  ? Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        m.bot
                                            ? l10n.t('bot')
                                            : (m.role == 'owner'
                                                  ? l10n.t('owner')
                                                  : l10n.t('admin')),
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                ],
                // Shared photos
                if (photos.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    l10n.t('shared_photos'),
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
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
                        borderRadius: BorderRadius.circular(8),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CachedNetworkImage(
                            imageUrl: m.mediaUrl(
                              chat.chatId,
                              thumb: true,
                              origin: origin,
                            ),
                            httpHeaders: authHeaders,
                            fit: BoxFit.cover,
                            placeholder: (_, _) =>
                                ColoredBox(color: chatColors.subtle),
                            errorWidget: (_, _, _) => ColoredBox(
                              color: chatColors.subtle,
                              child: Icon(
                                Icons.broken_image_outlined,
                                size: 20,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text(
                      l10n.t('conversation_id'),
                      style: theme.textTheme.labelMedium,
                    ),
                    subtitle: Text(_idLabel),
                    trailing: IconButton(
                      tooltip: l10n.t('copy_id'),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: _idLabel));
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String get _idLabel => chat.threadId > 0
      ? '${chat.chatId} · ${l10n.t('topic')} ${chat.threadId}'
      : chat.chatId;

  String _subtitle() {
    final count = info.membersCount > 0 ? info.membersCount : chat.membersCount;
    return switch (chat.kind) {
      ChatKind.wa => l10n.t('wa_bridge'),
      ChatKind.dm => l10n.t('direct_message'),
      ChatKind.channel =>
        count > 0
            ? '${l10n.t('channel')} · $count ${l10n.t('subscribers_count')}'
            : l10n.t('channel'),
      ChatKind.group =>
        count > 0
            ? '${chat.isForum ? l10n.t('forum') : l10n.t('group')} · $count ${l10n.t('members_count')}'
            : (chat.isForum ? l10n.t('forum') : l10n.t('group')),
    };
  }
}
