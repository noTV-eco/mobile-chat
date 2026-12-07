import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../api/chat_api.dart';
import '../crypto/chat_e2ee.dart';
import '../i18n/chat_l10n.dart';
import '../i18n/chat_errors.dart';
import '../models/chat_models.dart';
import '../theme.dart';
import 'widgets/chat_avatar.dart';

class ConversationPane extends StatefulWidget {
  const ConversationPane({
    super.key,
    required this.chat,
    required this.api,
    required this.e2ee,
    required this.l10n,
    required this.messages,
    required this.hasMore,
    required this.loadingMessages,
    required this.info,
    required this.availableReactions,
    required this.typingSender,
    required this.showBackButton,
    required this.infoOpen,
    required this.activeTopicId,
    required this.onBack,
    required this.onToggleInfo,
    required this.onLoadOlder,
    required this.onMessageSent,
    required this.onMessageEdited,
    required this.onMessagesDeleted,
    required this.onReactionsUpdated,
    required this.onConfigureE2ee,
    required this.onSelectTopic,
    required this.onCallAction,
    this.origin = kChatOrigin,
    this.encryption = const E2eeStatus(),
    this.messageError,
    this.onRetry,
  });

  final ChatDialog chat;
  final ChatApi api;
  final ChatE2eeService e2ee;
  final ChatL10n l10n;
  final List<ChatMessage> messages;
  final bool hasMore;
  final bool loadingMessages;
  final ChatInfoBundle info;
  final List<String> availableReactions;
  final String? typingSender;
  final bool showBackButton;
  final bool infoOpen;
  final int activeTopicId;
  final VoidCallback onBack;
  final VoidCallback onToggleInfo;
  final Future<void> Function() onLoadOlder;
  final void Function(ChatMessage msg) onMessageSent;
  final void Function(ChatMessage msg) onMessageEdited;
  final void Function(List<int> msgIds) onMessagesDeleted;
  final void Function(int msgId, List<MessageReaction> reactions)
  onReactionsUpdated;
  final VoidCallback onConfigureE2ee;
  final ValueChanged<int> onSelectTopic;
  final Future<void> Function(String action, {bool? muted}) onCallAction;
  final String origin;
  final E2eeStatus encryption;
  final String? messageError;
  final VoidCallback? onRetry;

  @override
  State<ConversationPane> createState() => _ConversationPaneState();
}

class _ConversationPaneState extends State<ConversationPane> {
  final _inputCtrl = TextEditingController();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  ChatMessage? _replyTo;
  ChatMessage? _editing;
  ({String name, Uint8List bytes})? _attachment;

  bool _searchOpen = false;
  bool _searching = false;
  List<ChatMessage> _searchMatches = const [];
  int? _highlightedMsgId;

  bool _sending = false;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);

  // Voice playback state
  AudioPlayer? _audioPlayer;
  int? _playingMsgId;
  bool _isPlayingAudio = false;

  // Decrypted text cache: "msgId:<passphraseHash>" -> plaintext
  final Map<String, String?> _decryptedCache = {};

  int get _effectiveThreadId =>
      widget.activeTopicId > 0 ? widget.activeTopicId : widget.chat.threadId;

  @override
  void initState() {
    super.initState();
    _decryptVisibleMessages();
    _scrollToLatest();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  @override
  void didUpdateWidget(covariant ConversationPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.messages.isNotEmpty &&
        (oldWidget.messages.isEmpty ||
            (oldWidget.messages.last.id != widget.messages.last.id &&
                (!_scrollCtrl.hasClients ||
                    _scrollCtrl.position.extentAfter < 160)))) {
      _scrollToLatest();
    }
    if (oldWidget.chat.key != widget.chat.key ||
        oldWidget.activeTopicId != widget.activeTopicId) {
      _inputCtrl.clear();
      _decryptedCache.clear();
      _replyTo = null;
      _editing = null;
      _attachment = null;
      _searchOpen = false;
      _searchMatches = const [];
      _searchCtrl.clear();
      _stopAudio();
    }
    _decryptVisibleMessages();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _audioPlayer?.dispose();
    super.dispose();
  }

  Future<void> _decryptVisibleMessages() async {
    final pass = widget.e2ee.activePassphrase(widget.chat.key);
    if (pass == null || pass.isEmpty) return;
    final passHash = pass.hashCode;
    var updated = false;
    for (final m in widget.messages) {
      if (!ChatE2eeService.isEncryptedText(m.displayText)) continue;
      final cacheKey = '${m.id}:${m.displayText}:$passHash';
      if (_decryptedCache.containsKey(cacheKey)) continue;
      final clear = await widget.e2ee.decrypt(m.displayText, pass);
      _decryptedCache[cacheKey] = clear;
      updated = true;
    }
    if (updated && mounted) setState(() {});
  }

  String? _decryptedFor(ChatMessage msg) {
    final pass = widget.e2ee.activePassphrase(widget.chat.key);
    if (pass == null || pass.isEmpty) return null;
    return _decryptedCache['${msg.id}:${msg.displayText}:${pass.hashCode}'];
  }

  Future<void> _stopAudio() async {
    try {
      await _audioPlayer?.stop();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _playingMsgId = null;
        _isPlayingAudio = false;
      });
    }
  }

  Future<void> _toggleVoicePlay(ChatMessage msg) async {
    if (_playingMsgId == msg.id && _isPlayingAudio) {
      await _audioPlayer?.pause();
      if (mounted) setState(() => _isPlayingAudio = false);
      return;
    }
    try {
      _audioPlayer ??= AudioPlayer();
      if (_playingMsgId != msg.id) {
        await _audioPlayer!.setUrl(
          msg.mediaUrl(widget.chat.chatId, origin: widget.origin),
          headers: widget.api.auth.authHeaders(),
        );
      }
      if (mounted) {
        setState(() {
          _playingMsgId = msg.id;
          _isPlayingAudio = true;
        });
      }
      unawaited(
        _audioPlayer!
            .play()
            .then((_) {
              if (mounted && _playingMsgId == msg.id) {
                setState(() => _isPlayingAudio = false);
              }
            })
            .catchError((_) {
              if (mounted) setState(() => _isPlayingAudio = false);
            }),
      );
    } catch (_) {
      if (mounted) setState(() => _isPlayingAudio = false);
    }
  }

  void _onInputChanged(String val) {
    if (val.trim().isEmpty) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) > const Duration(seconds: 4)) {
      _lastTypingSent = now;
      widget.api.sendTyping(widget.chat.chatId, threadId: _effectiveThreadId);
    }
  }

  Future<void> _recordVoice() async {
    if (_sending) return;
    final recorder = AudioRecorder();
    String? recordingPath;
    setState(() => _sending = true);
    try {
      if (!await recorder.hasPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(widget.l10n.t('microphone_denied'))),
          );
        }
        return;
      }
      final directory = await getTemporaryDirectory();
      recordingPath =
          '${directory.path}/chat-voice-${DateTime.now().microsecondsSinceEpoch}.m4a';
      await recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: recordingPath,
      );
      final started = DateTime.now();
      if (!mounted) return;
      final send = await showModalBottomSheet<bool>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.mic, size: 40),
                const SizedBox(height: 12),
                Text(widget.l10n.t('recording_voice')),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: Text(widget.l10n.t('cancel')),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(widget.l10n.t('send_message')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await recorder.stop();
      if (send != true || !mounted) return;
      final bytes = await File(recordingPath).readAsBytes();
      if (bytes.length > 12 * 1024 * 1024) {
        throw const ChatApiException(413, '', code: 'too_large');
      }
      final sent = await widget.api.sendVoiceMessage(
        widget.chat.chatId,
        fileBase64: base64Encode(bytes),
        duration: DateTime.now().difference(started).inSeconds,
        threadId: _effectiveThreadId,
        replyTo: _replyTo?.id ?? 0,
      );
      if (mounted && sent != null) {
        widget.onMessageSent(sent);
        setState(() => _replyTo = null);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(e, widget.l10n))));
      }
    } finally {
      await recorder.dispose();
      if (recordingPath != null) {
        try {
          await File(recordingPath).delete();
        } catch (_) {}
      }
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAttachment({bool audioOnly = false}) async {
    final l10n = widget.l10n;
    try {
      final result = await FilePicker.platform.pickFiles(
        type: audioOnly ? FileType.audio : FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) return;
      if (bytes.length > 12 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(l10n.t('file_too_large'))));
        }
        return;
      }
      if (audioOnly) {
        setState(() => _sending = true);
        try {
          final sent = await widget.api.sendVoiceMessage(
            widget.chat.chatId,
            fileBase64: base64Encode(bytes),
            threadId: _effectiveThreadId,
            replyTo: _replyTo?.id ?? 0,
          );
          if (sent != null) widget.onMessageSent(sent);
          if (mounted) setState(() => _replyTo = null);
        } finally {
          if (mounted) setState(() => _sending = false);
        }
      } else {
        setState(() => _attachment = (name: file.name, bytes: bytes));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(e, widget.l10n))));
      }
    }
  }

  Future<void> _send() async {
    final rawText = _inputCtrl.text.trim();
    if (_sending || (rawText.isEmpty && _attachment == null)) return;
    setState(() => _sending = true);
    try {
      final outgoingText = rawText;
      final status = await widget.api.fetchE2eeStatus(
        widget.chat.chatId,
        threadId: _effectiveThreadId,
      );

      if (_editing != null) {
        final edited = await widget.api.editMessage(
          widget.chat.chatId,
          _editing!.id,
          outgoingText,
          threadId: _effectiveThreadId,
          e2ee: _editing!.isEncrypted,
        );
        if (edited != null) widget.onMessageEdited(edited);
        _editing = null;
      } else {
        final sent = await widget.api.sendMessage(
          widget.chat.chatId,
          text: outgoingText,
          e2ee: status.enabled,
          threadId: _effectiveThreadId,
          replyTo: _replyTo?.id ?? 0,
          fileBase64: _attachment != null
              ? base64Encode(_attachment!.bytes)
              : null,
          fileName: _attachment?.name,
        );
        if (sent != null) widget.onMessageSent(sent);
        _replyTo = null;
        _attachment = null;
      }
      _inputCtrl.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(e, widget.l10n))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _toggleReaction(ChatMessage msg, String emoji) async {
    final normalized = emoji == '❤️' ? '❤' : emoji;
    final alreadyChosen = msg.reactions.any(
      (r) => r.chosen && (r.emoji == normalized || r.emoji == emoji),
    );
    try {
      final reactions = await widget.api.react(
        widget.chat.chatId,
        msgId: msg.id,
        emoji: normalized,
        remove: alreadyChosen,
        threadId: _effectiveThreadId,
        waJid: widget.chat.waJid,
      );
      widget.onReactionsUpdated(msg.id, reactions);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(e, widget.l10n))));
      }
    }
  }

  Future<void> _confirmDelete(ChatMessage msg) async {
    final l10n = widget.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('delete_message_title')),
        content: Text(l10n.t('delete_message_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.t('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.deleteMessages(widget.chat.chatId, [msg.id]);
      widget.onMessagesDeleted([msg.id]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(e, widget.l10n))));
      }
    }
  }

  void _showMessageActions(ChatMessage msg) {
    final l10n = widget.l10n;
    final decoded = _decryptedFor(msg);
    final effectiveText = decoded ?? msg.displayText;

    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final emoji in widget.availableReactions.take(8))
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ActionChip(
                          label: Text(
                            emoji,
                            style: const TextStyle(fontSize: 18),
                          ),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _toggleReaction(msg, emoji);
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 20),
              if (!widget.chat.readOnly)
                ListTile(
                  leading: const Icon(Icons.reply),
                  title: Text(l10n.t('reply')),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() {
                      _editing = null;
                      _replyTo = msg;
                    });
                  },
                ),
              if (msg.canEdit && !widget.chat.readOnly)
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: Text(l10n.t('edit')),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() {
                      _replyTo = null;
                      _editing = msg;
                      _inputCtrl.text = effectiveText;
                    });
                  },
                ),
              if (effectiveText.isNotEmpty)
                ListTile(
                  leading: const Icon(Icons.copy),
                  title: Text(l10n.t('copy')),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await Clipboard.setData(ClipboardData(text: effectiveText));
                    if (mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(l10n.t('copied'))));
                    }
                  },
                ),
              if (msg.canDelete)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  title: Text(
                    l10n.t('delete'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _confirmDelete(msg);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openStickerSheet() async {
    final l10n = widget.l10n;
    const quickEmojis = [
      '👍',
      '❤️',
      '😂',
      '🔥',
      '🎉',
      '🙌',
      '😍',
      '🤔',
      '🙏',
      '✨',
      '😎',
      '🥳',
    ];
    List<StickerPack> packs;
    try {
      packs = (await widget.api.fetchStickerLibrary()).packs;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(describeError(e, l10n))));
      }
      return;
    }
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.t('stickers_emoji'),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in quickEmojis)
                    ActionChip(
                      label: Text(e, style: const TextStyle(fontSize: 20)),
                      onPressed: () {
                        _inputCtrl.text = '${_inputCtrl.text}$e';
                        Navigator.of(ctx).pop();
                      },
                    ),
                ],
              ),
              const Divider(height: 24),
              Text(
                l10n.t('sticker_packs'),
                style: Theme.of(ctx).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              if (packs.isEmpty)
                Text(
                  l10n.t('no_sticker_packs'),
                  style: Theme.of(ctx).textTheme.bodySmall,
                )
              else
                SizedBox(
                  height: 140,
                  child: ListView.builder(
                    itemCount: packs.length,
                    itemBuilder: (_, i) {
                      final pack = packs[i];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.emoji_emotions_outlined),
                        title: Text(pack.title),
                        trailing: Text('${pack.count}'),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          final items = await widget.api.fetchStickerPackItems(
                            pack.shortName,
                          );
                          if (!mounted || items.isEmpty) return;
                          final sent = await widget.api.sendSticker(
                            widget.chat.chatId,
                            items.first,
                            threadId: _effectiveThreadId,
                            replyTo: _replyTo?.id ?? 0,
                          );
                          if (sent != null) widget.onMessageSent(sent);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runSearch(String query) async {
    setState(() => _searching = true);
    try {
      final res = await widget.api.searchMessages(
        widget.chat.chatId,
        query,
        threadId: _effectiveThreadId,
      );
      if (mounted && _searchCtrl.text.trim() == query.trim()) {
        setState(() => _searchMatches = res);
      }
    } catch (_) {
      if (mounted) setState(() => _searchMatches = const []);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _openPhotoViewer(ChatMessage msg) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: CachedNetworkImage(
                  imageUrl: msg.mediaUrl(
                    widget.chat.chatId,
                    origin: widget.origin,
                  ),
                  httpHeaders: widget.api.auth.authHeaders(),
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: IconButton.filledTonal(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);
    final e2eeUnlocked = widget.encryption.enabled;
    final call = widget.info.call;

    return Column(
      children: [
        // Conversation Header
        Material(
          color: theme.colorScheme.surface,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    if (widget.showBackButton)
                      IconButton(
                        icon: const Icon(Icons.arrow_back),
                        onPressed: widget.onBack,
                      ),
                    const SizedBox(width: 4),
                    ChatAvatar(
                      title: widget.chat.title,
                      seed: widget.chat.key,
                      imageUrl: widget.chat.avatarUrl(origin: widget.origin),
                      headers: widget.api.auth.authHeaders(),
                      radius: 19,
                      kind: widget.chat.kind,
                      showBadge: true,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: widget.onToggleInfo,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.chat.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                widget.typingSender != null
                                    ? '${widget.typingSender!} ${l10n.t('is_typing')}'
                                    : _chatSubtitle(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: widget.typingSender != null
                                      ? theme.colorScheme.primary
                                      : theme.textTheme.bodySmall?.color,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.t(
                        widget.encryption.enabled ? 'e2ee_on' : 'e2ee_off',
                      ),
                      icon: Icon(
                        e2eeUnlocked
                            ? Icons.lock_open_rounded
                            : Icons.lock_outline_rounded,
                        color: e2eeUnlocked
                            ? NoemtChatTheme.e2eeUnlocked
                            : null,
                      ),
                      onPressed: widget.onConfigureE2ee,
                    ),
                    IconButton(
                      tooltip: l10n.t('search_in_chat'),
                      icon: Icon(_searchOpen ? Icons.search_off : Icons.search),
                      onPressed: () => setState(() {
                        _searchOpen = !_searchOpen;
                        if (!_searchOpen) {
                          _searchMatches = const [];
                          _searchCtrl.clear();
                        }
                      }),
                    ),
                    IconButton(
                      tooltip: l10n.t('room_details'),
                      icon: Icon(
                        widget.infoOpen ? Icons.info : Icons.info_outline,
                      ),
                      onPressed: widget.onToggleInfo,
                    ),
                  ],
                ),
              ),
              if (call.active)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  color: NoemtChatTheme.e2eeUnlocked.withValues(alpha: 0.14),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.spatial_audio_off,
                        size: 18,
                        color: NoemtChatTheme.e2eeUnlocked,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${l10n.t('call_active')}${call.participantsCount > 0 ? ' · ${call.participantsCount} ${l10n.t('call_participants')}' : ''}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            widget.onCallAction(call.joined ? 'leave' : 'join'),
                        child: Text(
                          call.joined
                              ? l10n.t('call_leave')
                              : l10n.t('call_join'),
                        ),
                      ),
                    ],
                  ),
                ),
              if (widget.info.topics.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    children: [
                      ChoiceChip(
                        label: Text(l10n.t('all_topics')),
                        selected: widget.activeTopicId == 0,
                        onSelected: (_) => widget.onSelectTopic(0),
                      ),
                      const SizedBox(width: 6),
                      for (final topic in widget.info.topics) ...[
                        ChoiceChip(
                          label: Text(
                            '${topic.iconEmoji.isNotEmpty ? '${topic.iconEmoji} ' : ''}${topic.title}',
                          ),
                          selected: widget.activeTopicId == topic.id,
                          onSelected: (_) => widget.onSelectTopic(topic.id),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              if (_searchOpen)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                  child: Column(
                    children: [
                      TextField(
                        controller: _searchCtrl,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: l10n.t('search_messages'),
                          prefixIcon: const Icon(Icons.search, size: 18),
                          suffixIcon: _searching
                              ? const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        onSubmitted: _runSearch,
                      ),
                      if (_searchMatches.isNotEmpty)
                        SizedBox(
                          height: 120,
                          child: ListView.builder(
                            itemCount: _searchMatches.length,
                            itemBuilder: (_, i) {
                              final m = _searchMatches[i];
                              return ListTile(
                                dense: true,
                                title: Text(
                                  m.displayText.isNotEmpty
                                      ? m.displayText
                                      : l10n.mediaLabel(m.mediaType),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  m.senderName.isNotEmpty
                                      ? m.senderName
                                      : _fmtTime(m.date),
                                ),
                                onTap: () =>
                                    setState(() => _highlightedMsgId = m.id),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              const Divider(height: 1),
            ],
          ),
        ),
        // Message Timeline
        Expanded(
          child: widget.messageError != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.messageError!),
                      TextButton(
                        onPressed: widget.onRetry,
                        child: Text(l10n.t('retry')),
                      ),
                    ],
                  ),
                )
              : widget.loadingMessages && widget.messages.isEmpty
              ? Center(child: Text(l10n.t('loading_messages')))
              : widget.messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 42,
                          color: theme.hintColor,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l10n.t('no_messages'),
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.t('start_conversation_hint'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  itemCount: widget.messages.length + (widget.hasMore ? 1 : 0),
                  itemBuilder: (ctx, index) {
                    if (widget.hasMore && index == 0) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: OutlinedButton(
                            onPressed: widget.onLoadOlder,
                            child: Text(l10n.t('load_older')),
                          ),
                        ),
                      );
                    }
                    final msgIndex = widget.hasMore ? index - 1 : index;
                    final msg = widget.messages[msgIndex];
                    final prev = msgIndex > 0
                        ? widget.messages[msgIndex - 1]
                        : null;
                    final showDate =
                        prev == null || !_sameDay(prev.date, msg.date);
                    return Column(
                      children: [
                        if (showDate) _buildDatePill(msg.date),
                        _buildMessageRow(msg),
                      ],
                    );
                  },
                ),
        ),
        // Composer or Read-Only Bar
        const Divider(height: 1),
        if (widget.chat.readOnly)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            color: theme.colorScheme.surface,
            child: Text(
              l10n.t('channel_readonly'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          )
        else
          _buildComposer(theme, l10n, e2eeUnlocked),
      ],
    );
  }

  Widget _buildDatePill(int epochSec) {
    final label = _fmtDateLabel(epochSec);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest
              .withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label, style: Theme.of(context).textTheme.labelSmall),
      ),
    );
  }

  Widget _buildMessageRow(ChatMessage msg) {
    final theme = Theme.of(context);
    final l10n = widget.l10n;

    if (msg.isService) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.55,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              msg.displayText.isNotEmpty ? msg.displayText : msg.serviceAction,
              style: theme.textTheme.labelSmall,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final isOut = msg.out;
    final isGroupLike =
        widget.chat.kind == ChatKind.group || widget.chat.kind == ChatKind.wa;
    final highlighted = _highlightedMsgId == msg.id;
    final isEncrypted =
        msg.isLockedE2ee || ChatE2eeService.isEncryptedText(msg.displayText);
    final decrypted = isEncrypted ? _decryptedFor(msg) : null;

    final bubbleColor = highlighted
        ? theme.colorScheme.primaryContainer
        : (isOut
              ? theme.colorScheme.primary.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.28 : 0.14,
                )
              : theme.colorScheme.surface);

    final senderColor = NoemtChatTheme.senderColor(
      msg.senderId.isNotEmpty ? msg.senderId : msg.senderName,
      hexOverride: msg.senderColor,
    );

    final bubble = GestureDetector(
      onLongPress: () => _showMessageActions(msg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isOut ? 16 : 4),
              bottomRight: Radius.circular(isOut ? 4 : 16),
            ),
            border: Border.all(
              color: isOut
                  ? theme.colorScheme.primary.withValues(alpha: 0.35)
                  : theme.dividerColor,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isOut && isGroupLike && msg.senderName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    msg.senderName,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: senderColor,
                    ),
                  ),
                ),
              if (msg.replyPreview != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.55,
                    ),
                    border: Border(
                      left: BorderSide(
                        color: theme.colorScheme.primary,
                        width: 3,
                      ),
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        msg.replyPreview!.senderName,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        msg.replyPreview!.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              if (msg.hasMedia) _buildMediaContent(msg),
              if (isEncrypted)
                _buildEncryptedBody(decrypted)
              else if (msg.displayText.isNotEmpty)
                SelectableText(
                  msg.displayText,
                  style: theme.textTheme.bodyMedium,
                ),
              if (msg.reactions.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final r in msg.reactions)
                      InkWell(
                        onTap: () => _toggleReaction(msg, r.emoji),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: r.chosen
                                ? theme.colorScheme.primary.withValues(
                                    alpha: 0.22,
                                  )
                                : theme.colorScheme.surfaceContainerHighest
                                      .withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(12),
                            border: r.chosen
                                ? Border.all(color: theme.colorScheme.primary)
                                : null,
                          ),
                          child: Text(
                            '${r.displayLabel} ${r.count}',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isEncrypted)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Icon(
                        decrypted != null ? Icons.lock_open : Icons.lock,
                        size: 12,
                        color: decrypted != null
                            ? NoemtChatTheme.e2eeUnlocked
                            : NoemtChatTheme.e2eeGold,
                      ),
                    ),
                  if (msg.edited)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Text(
                        l10n.t('edited'),
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  Text(_fmtTime(msg.date), style: theme.textTheme.labelSmall),
                  if (isOut) ...[
                    const SizedBox(width: 4),
                    Icon(
                      msg.id <= widget.chat.readOutboxMaxId
                          ? Icons.done_all
                          : Icons.done,
                      size: 14,
                      color: msg.id <= widget.chat.readOutboxMaxId
                          ? theme.colorScheme.primary
                          : theme.hintColor,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: isOut
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isOut && isGroupLike) ...[
            ChatAvatar(
              title: msg.senderName.isNotEmpty ? msg.senderName : '?',
              seed: msg.senderId.isNotEmpty ? msg.senderId : msg.senderName,
              imageUrl: msg.senderId.isNotEmpty
                  ? '${widget.origin}/api/avatar/${Uri.encodeComponent(msg.senderId)}'
                  : null,
              headers: widget.api.auth.authHeaders(),
              radius: 14,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(child: bubble),
        ],
      ),
    );
  }

  Widget _buildEncryptedBody(String? decrypted) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);
    if (decrypted != null) {
      return SelectableText(decrypted, style: theme.textTheme.bodyMedium);
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.lock_outline,
          size: 16,
          color: NoemtChatTheme.e2eeGold,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            l10n.t('e2ee_locked'),
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          onPressed: widget.onConfigureE2ee,
          child: Text(l10n.t('e2ee_unlock')),
        ),
      ],
    );
  }

  Widget _buildMediaContent(ChatMessage msg) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);
    final headers = widget.api.auth.authHeaders();

    if (msg.mediaType == 'photo' || msg.mediaType == 'sticker') {
      final isSticker = msg.mediaType == 'sticker';
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: InkWell(
          onTap: isSticker ? null : () => _openPhotoViewer(msg),
          borderRadius: BorderRadius.circular(10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isSticker ? 160 : 280,
                maxHeight: isSticker ? 160 : 280,
              ),
              child: CachedNetworkImage(
                imageUrl: msg.mediaUrl(
                  widget.chat.chatId,
                  thumb: !isSticker,
                  origin: widget.origin,
                ),
                httpHeaders: headers,
                fit: BoxFit.cover,
                placeholder: (_, _) => Container(
                  width: 140,
                  height: 110,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                errorWidget: (_, _, _) => Container(
                  padding: const EdgeInsets.all(14),
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSticker
                            ? Icons.emoji_emotions_outlined
                            : Icons.photo_outlined,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        isSticker && msg.stickerEmoji.isNotEmpty
                            ? msg.stickerEmoji
                            : l10n.mediaLabel(msg.mediaType),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (msg.mediaType == 'voice' || msg.mediaType == 'audio') {
      final playing = _playingMsgId == msg.id && _isPlayingAudio;
      final durSec = msg.mediaDuration.round();
      final durText =
          '${durSec ~/ 60}:${(durSec % 60).toString().padLeft(2, '0')}';
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.6,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filledTonal(
                visualDensity: VisualDensity.compact,
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                onPressed: () => _toggleVoicePlay(msg),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.mediaLabel(msg.mediaType),
                    style: theme.textTheme.labelMedium,
                  ),
                  Text(durText, style: theme.textTheme.labelSmall),
                ],
              ),
            ],
          ),
        ),
      );
    }

    // Video / GIF / Document card
    final icon = switch (msg.mediaType) {
      'video' => Icons.videocam_outlined,
      'gif' => Icons.gif_box_outlined,
      _ => Icons.insert_drive_file_outlined,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.6,
          ),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                msg.fileName.isNotEmpty
                    ? msg.fileName
                    : l10n.mediaLabel(msg.mediaType),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(ThemeData theme, ChatL10n l10n, bool e2eeUnlocked) {
    return Container(
      color: theme.colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyTo != null || _editing != null || _attachment != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.6,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      _editing != null
                          ? Icons.edit
                          : (_attachment != null
                                ? Icons.attach_file
                                : Icons.reply),
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _editing != null
                            ? '${l10n.t('editing_message')}: ${_editing!.displayText}'
                            : (_attachment != null
                                  ? '${l10n.t('attachment_ready')}: ${_attachment!.name}'
                                  : '${l10n.t('replying_to')} ${_replyTo!.senderName.isNotEmpty ? _replyTo!.senderName : l10n.t('you')}: ${_replyTo!.displayText}'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() {
                        _replyTo = null;
                        _editing = null;
                        _attachment = null;
                      }),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                PopupMenuButton<String>(
                  tooltip: l10n.t('attach_file'),
                  enabled: !_sending,
                  icon: const Icon(Icons.add_circle_outline),
                  onSelected: (value) {
                    if (value == 'file') {
                      _pickAttachment();
                    } else {
                      _openStickerSheet();
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'file',
                      child: Text(l10n.t('attach_file')),
                    ),
                    PopupMenuItem(
                      value: 'emoji',
                      child: Text(l10n.t('stickers_emoji')),
                    ),
                  ],
                ),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.send,
                    onChanged: _onInputChanged,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: e2eeUnlocked
                          ? '🔒 ${l10n.t('message_hint')}'
                          : l10n.t('message_hint'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: l10n.t('send_voice'),
                  icon: const Icon(Icons.mic_none),
                  onPressed: _sending ? null : _recordVoice,
                ),
                IconButton.filled(
                  tooltip: l10n.t('send_message'),
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _chatSubtitle() {
    final l10n = widget.l10n;
    final count = widget.info.membersCount > 0
        ? widget.info.membersCount
        : widget.chat.membersCount;
    return switch (widget.chat.kind) {
      ChatKind.wa => l10n.t('wa_bridge'),
      ChatKind.dm => l10n.t('direct_message'),
      ChatKind.channel =>
        count > 0
            ? '${l10n.t('channel')} · $count ${l10n.t('subscribers_count')}'
            : l10n.t('channel'),
      ChatKind.group =>
        count > 0
            ? '${widget.chat.isForum ? l10n.t('forum') : l10n.t('group')} · $count ${l10n.t('members_count')}'
            : (widget.chat.isForum ? l10n.t('forum') : l10n.t('group')),
    };
  }

  bool _sameDay(int aSec, int bSec) {
    final a = DateTime.fromMillisecondsSinceEpoch(aSec * 1000);
    final b = DateTime.fromMillisecondsSinceEpoch(bSec * 1000);
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _fmtDateLabel(int epochSec) {
    if (epochSec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    if (target == today) return widget.l10n.t('today');
    if (target == today.subtract(const Duration(days: 1))) {
      return widget.l10n.t('yesterday');
    }
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _fmtTime(int epochSec) {
    if (epochSec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
