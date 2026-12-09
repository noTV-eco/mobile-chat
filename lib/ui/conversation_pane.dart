import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';

import '../api/chat_api.dart';
import '../crypto/chat_e2ee.dart';
import '../i18n/chat_l10n.dart';
import '../i18n/chat_errors.dart';
import '../models/chat_models.dart';
import '../theme.dart';
import 'widgets/bubble.dart';
import 'widgets/chat_avatar.dart';
import 'widgets/sheet_actions.dart';
import 'widgets/state_views.dart';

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
  final _inputFocus = FocusNode();

  /// Shows the "jump to latest" button; a notifier so scrolling does not
  /// rebuild the whole pane.
  final _showJump = ValueNotifier<bool>(false);
  final Map<int, GlobalKey> _msgKeys = {};
  Timer? _highlightTimer;
  bool _searchedOnce = false;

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
    _scrollCtrl.addListener(_onScroll);
    _decryptVisibleMessages();
    _scrollToLatest();
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final show = _scrollCtrl.position.extentAfter > 600;
    if (_showJump.value != show) _showJump.value = show;
  }

  void _animateToLatest() {
    if (!_scrollCtrl.hasClients) return;
    HapticFeedback.selectionClick();
    _scrollCtrl.animateTo(
      _scrollCtrl.position.maxScrollExtent,
      duration: Motion.medium,
      curve: Motion.curve,
    );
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
      _searchedOnce = false;
      _searchCtrl.clear();
      _msgKeys.clear();
      _highlightedMsgId = null;
      _stopAudio();
    }
    _decryptVisibleMessages();
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _searchCtrl.dispose();
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _inputFocus.dispose();
    _showJump.dispose();
    _highlightTimer?.cancel();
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
      HapticFeedback.mediumImpact();
      final send = await showModalBottomSheet<bool>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        builder: (ctx) => _RecordingSheet(l10n: widget.l10n, started: started),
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
      HapticFeedback.lightImpact();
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
    final confirmed = await confirmAction(
      context,
      icon: Icons.delete_outline_rounded,
      title: l10n.t('delete_message_title'),
      message: l10n.t('delete_message_confirm'),
      confirmLabel: l10n.t('delete'),
      cancelLabel: l10n.t('cancel'),
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await widget.api.deleteMessages(widget.chat.chatId, [msg.id]);
      widget.onMessagesDeleted([msg.id]);
    } catch (e) {
      _snack(describeError(e, widget.l10n));
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showMessageActions(ChatMessage msg) {
    final l10n = widget.l10n;
    final decoded = _decryptedFor(msg);
    final effectiveText = decoded ?? msg.displayText;
    HapticFeedback.mediumImpact();

    void reply(BuildContext ctx) {
      Navigator.of(ctx).pop();
      setState(() {
        _editing = null;
        _replyTo = msg;
      });
      _inputFocus.requestFocus();
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;
        final colors = ChatColors.of(ctx);
        final preview = ChatE2eeService.isEncryptedText(effectiveText)
            ? l10n.t('e2ee_locked')
            : (effectiveText.isNotEmpty
                  ? effectiveText
                  : l10n.mediaLabel(msg.mediaType));
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              Insets.lg,
              0,
              Insets.lg,
              Insets.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The message being acted on, as a small quote.
                Container(
                  padding: const EdgeInsets.fromLTRB(
                    Insets.md + 2,
                    Insets.md,
                    Insets.md + 2,
                    Insets.md,
                  ),
                  decoration: BoxDecoration(
                    color: msg.out ? colors.own : colors.surface,
                    borderRadius: BorderRadius.circular(Radii.lg),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        msg.out
                            ? l10n.t('you')
                            : (msg.senderName.isNotEmpty
                                  ? msg.senderName
                                  : widget.chat.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: msg.out ? colors.onOwnMuted : colors.muted,
                        ),
                      ),
                      const SizedBox(height: Insets.xxs),
                      Text(
                        preview,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: msg.out ? colors.onOwn : scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.chat.readOnly &&
                    widget.availableReactions.isNotEmpty) ...[
                  const SizedBox(height: Insets.md),
                  Container(
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                    padding: const EdgeInsets.all(Insets.xs),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final emoji in widget.availableReactions.take(8))
                            _ReactionButton(
                              emoji: emoji,
                              chosen: msg.reactions.any(
                                (r) => r.chosen && r.emoji == emoji,
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _toggleReaction(msg, emoji);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: Insets.md),
                SheetActionGroup(
                  children: [
                    if (!widget.chat.readOnly)
                      SheetAction(
                        icon: Icons.reply_rounded,
                        label: l10n.t('reply'),
                        onTap: () => reply(ctx),
                      ),
                    if (msg.canEdit && !widget.chat.readOnly)
                      SheetAction(
                        icon: Icons.edit_rounded,
                        label: l10n.t('edit'),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          setState(() {
                            _replyTo = null;
                            _editing = msg;
                            _inputCtrl.text = effectiveText;
                            _inputCtrl.selection = TextSelection.collapsed(
                              offset: effectiveText.length,
                            );
                          });
                          _inputFocus.requestFocus();
                        },
                      ),
                    if (effectiveText.isNotEmpty)
                      SheetAction(
                        icon: Icons.copy_rounded,
                        label: l10n.t('copy'),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          await Clipboard.setData(
                            ClipboardData(text: effectiveText),
                          );
                          HapticFeedback.selectionClick();
                          _snack(l10n.t('copied'));
                        },
                      ),
                    if (msg.canDelete)
                      SheetAction(
                        icon: Icons.delete_outline_rounded,
                        label: l10n.t('delete'),
                        destructive: true,
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _confirmDelete(msg);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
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
    final packsFuture = widget.api.fetchStickerLibrary().then((l) => l.packs);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Insets.lg,
                0,
                Insets.lg,
                Insets.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.t('emoji'), style: theme.textTheme.titleMedium),
                  const SizedBox(height: Insets.sm),
                  Wrap(
                    spacing: Insets.xs,
                    runSpacing: Insets.xs,
                    children: [
                      for (final e in quickEmojis)
                        _ReactionButton(
                          emoji: e,
                          onTap: () {
                            _insertText(e);
                            Navigator.of(ctx).pop();
                          },
                        ),
                    ],
                  ),
                  const Divider(height: Insets.xl),
                  Text(
                    l10n.t('sticker_packs'),
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: Insets.sm),
                  FutureBuilder<List<StickerPack>>(
                    future: packsFuture,
                    builder: (context, snap) {
                      if (snap.connectionState != ConnectionState.done) {
                        return const Padding(
                          padding: EdgeInsets.all(Insets.lg),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snap.hasError) {
                        return ListTile(
                          leading: Icon(
                            Icons.error_outline_rounded,
                            color: theme.colorScheme.error,
                          ),
                          title: Text(l10n.t('stickers_load_failed')),
                        );
                      }
                      final packs = snap.data ?? const <StickerPack>[];
                      if (packs.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: Insets.sm,
                          ),
                          child: Text(
                            l10n.t('no_sticker_packs'),
                            style: theme.textTheme.bodySmall,
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final pack in packs)
                            ListTile(
                              leading: const Icon(
                                Icons.emoji_emotions_outlined,
                              ),
                              title: Text(
                                pack.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text(
                                '${pack.count}',
                                style: theme.textTheme.labelMedium,
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _sendFirstSticker(pack);
                              },
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _insertText(String text) {
    final value = _inputCtrl.value;
    final sel = value.selection;
    final start = sel.isValid ? sel.start : value.text.length;
    final end = sel.isValid ? sel.end : value.text.length;
    final next = value.text.replaceRange(start, end, text);
    _inputCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  Future<void> _sendFirstSticker(StickerPack pack) async {
    try {
      final items = await widget.api.fetchStickerPackItems(pack.shortName);
      if (!mounted || items.isEmpty) return;
      final sent = await widget.api.sendSticker(
        widget.chat.chatId,
        items.first,
        threadId: _effectiveThreadId,
        replyTo: _replyTo?.id ?? 0,
      );
      if (sent != null) {
        HapticFeedback.lightImpact();
        widget.onMessageSent(sent);
      }
    } catch (e) {
      _snack(describeError(e, widget.l10n));
    }
  }

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) return;
    setState(() {
      _searching = true;
      _searchedOnce = true;
    });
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

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _searchMatches = const [];
        _searchedOnce = false;
        _searchCtrl.clear();
      }
    });
  }

  GlobalKey _keyFor(int msgId) => _msgKeys.putIfAbsent(msgId, GlobalKey.new);

  /// Scrolls to a loaded message and flashes it. Messages older than the loaded
  /// page cannot be shown, which is explained in a snackbar.
  Future<void> _scrollToMessage(int msgId) async {
    final index = widget.messages.indexWhere((m) => m.id == msgId);
    if (index < 0) {
      _snack(widget.l10n.t('search_too_old'));
      return;
    }
    setState(() => _highlightedMsgId = msgId);
    if (_msgKeys[msgId]?.currentContext == null && _scrollCtrl.hasClients) {
      // Not built yet (off-screen): jump close to it, then fine-tune below.
      final pos = _scrollCtrl.position;
      final fraction = widget.messages.length <= 1
          ? 1.0
          : index / (widget.messages.length - 1);
      _scrollCtrl.jumpTo(
        (pos.maxScrollExtent * fraction).clamp(0.0, pos.maxScrollExtent),
      );
      await WidgetsBinding.instance.endOfFrame;
    }
    final target = _msgKeys[msgId]?.currentContext;
    if (target != null && target.mounted) {
      await Scrollable.ensureVisible(
        target,
        alignment: 0.35,
        duration: Motion.medium,
        curve: Motion.curve,
      );
    }
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _highlightedMsgId = null);
    });
  }

  void _openPhotoViewer(ChatMessage msg) {
    final headers = widget.api.auth.authHeaders();
    final thumbUrl = msg.mediaUrl(
      widget.chat.chatId,
      thumb: true,
      origin: widget.origin,
    );
    final fullUrl = msg.mediaUrl(widget.chat.chatId, origin: widget.origin);
    final closeLabel = widget.l10n.t('close');
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: Motion.medium,
        reverseTransitionDuration: Motion.medium,
        pageBuilder: (ctx, _, _) => _PhotoViewer(
          heroTag: _photoHeroTag(msg),
          url: fullUrl,
          placeholderUrl: thumbUrl,
          headers: headers,
          closeLabel: closeLabel,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  String _photoHeroTag(ChatMessage msg) => 'photo:${widget.chat.key}:${msg.id}';

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);
    final chatColors = ChatColors.of(context);
    final e2eeUnlocked = widget.encryption.enabled;
    final divider = Divider(color: chatColors.line);

    final Widget timeline;
    final String timelineKey;
    if (widget.messageError != null) {
      timelineKey = 'error';
      timeline = StateMessage(
        icon: Icons.cloud_off_rounded,
        title: l10n.t('messages_load_failed'),
        message: widget.messageError,
        actionLabel: widget.onRetry != null ? l10n.t('retry') : null,
        onAction: widget.onRetry,
        isError: true,
      );
    } else if (widget.loadingMessages && widget.messages.isEmpty) {
      timelineKey = 'loading';
      timeline = MessageListSkeleton(semanticLabel: l10n.t('loading_messages'));
    } else if (widget.messages.isEmpty) {
      timelineKey = 'empty';
      timeline = StateMessage(
        icon: Icons.waving_hand_rounded,
        title: l10n.t('no_messages'),
        message: widget.chat.readOnly
            ? null
            : l10n.t('start_conversation_hint'),
      );
    } else {
      timelineKey = 'list';
      timeline = _buildTimeline(l10n);
    }

    return ColoredBox(
      color: chatColors.ground,
      child: Column(
        children: [
          _buildHeader(theme, l10n, chatColors, e2eeUnlocked),
          divider,
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.fast,
              child: KeyedSubtree(key: ValueKey(timelineKey), child: timeline),
            ),
          ),
          if (widget.chat.readOnly) ...[
            divider,
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Insets.lg,
                  Insets.xs,
                  Insets.lg,
                  Insets.md,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Insets.sm),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.campaign_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: Insets.sm),
                      Flexible(
                        child: Text(
                          l10n.t('channel_readonly'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            divider,
            _buildComposer(theme, l10n, e2eeUnlocked),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader(
    ThemeData theme,
    ChatL10n l10n,
    ChatColors chatColors,
    bool e2eeUnlocked,
  ) {
    final call = widget.info.call;
    final chipRowHeight = 28 + MediaQuery.textScalerOf(context).scale(20);
    return ColoredBox(
      color: chatColors.ground,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Insets.xs,
                vertical: Insets.xs + 2,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 400;
                  return Row(
                    children: [
                      if (widget.showBackButton)
                        IconButton(
                          tooltip: l10n.t('go_back'),
                          icon: const Icon(Icons.arrow_back_rounded),
                          onPressed: widget.onBack,
                        )
                      else
                        const SizedBox(width: Insets.sm),
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: l10n.t('room_details'),
                          child: InkWell(
                            onTap: widget.onToggleInfo,
                            borderRadius: BorderRadius.circular(Radii.md),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Insets.xs,
                                vertical: Insets.xs,
                              ),
                              child: Row(
                                children: [
                                  ChatAvatar(
                                    title: widget.chat.title,
                                    seed: widget.chat.key,
                                    imageUrl: widget.chat.avatarUrl(
                                      origin: widget.origin,
                                    ),
                                    headers: widget.api.auth.authHeaders(),
                                    radius: 20,
                                    kind: widget.chat.kind,
                                    showBadge: true,
                                    ringColor: call.active
                                        ? chatColors.success
                                        : null,
                                  ),
                                  const SizedBox(width: Insets.md),
                                  Expanded(child: _buildTitleBlock(theme)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (!compact) ...[
                        _e2eeButton(l10n, chatColors, e2eeUnlocked),
                        IconButton(
                          tooltip: l10n.t('search_in_chat'),
                          isSelected: _searchOpen,
                          icon: const Icon(Icons.search_rounded),
                          selectedIcon: const Icon(Icons.search_off_rounded),
                          onPressed: _toggleSearch,
                        ),
                      ],
                      IconButton(
                        tooltip: l10n.t('room_details'),
                        isSelected: widget.infoOpen,
                        icon: const Icon(Icons.info_outline_rounded),
                        selectedIcon: const Icon(Icons.info_rounded),
                        onPressed: widget.onToggleInfo,
                      ),
                      if (compact)
                        PopupMenuButton<String>(
                          tooltip: MaterialLocalizations.of(context)
                              .showMenuTooltip,
                          icon: const Icon(Icons.more_vert_rounded),
                          onSelected: (v) => v == 'search'
                              ? _toggleSearch()
                              : widget.onConfigureE2ee(),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'search',
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  _searchOpen
                                      ? Icons.search_off_rounded
                                      : Icons.search_rounded,
                                ),
                                title: Text(l10n.t('search_in_chat')),
                              ),
                            ),
                            PopupMenuItem(
                              value: 'e2ee',
                              child: ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  e2eeUnlocked
                                      ? Icons.lock_rounded
                                      : Icons.lock_open_rounded,
                                  color: e2eeUnlocked
                                      ? chatColors.success
                                      : null,
                                ),
                                title: Text(l10n.t('e2ee_settings')),
                              ),
                            ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ),
            AnimatedSize(
              duration: Motion.medium,
              curve: Motion.curve,
              child: call.active
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Insets.md,
                        0,
                        Insets.md,
                        Insets.sm,
                      ),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(
                          Insets.md,
                          Insets.xxs,
                          Insets.xxs,
                          Insets.xxs,
                        ),
                        decoration: BoxDecoration(
                          color: chatColors.surface,
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.graphic_eq_rounded,
                              size: 18,
                              color: chatColors.success,
                            ),
                            const SizedBox(width: Insets.sm),
                            Expanded(
                              child: Text(
                                '${l10n.t('call_active')}${call.participantsCount > 0 ? ', ${call.participantsCount} ${l10n.t('call_participants')}' : ''}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: chatColors.success,
                              ),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                widget.onCallAction(
                                  call.joined ? 'leave' : 'join',
                                );
                              },
                              child: Text(
                                call.joined
                                    ? l10n.t('call_leave')
                                    : l10n.t('call_join'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            if (widget.info.topics.isNotEmpty)
              SizedBox(
                height: chipRowHeight + Insets.sm,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                    Insets.md,
                    0,
                    Insets.md,
                    Insets.sm,
                  ),
                  children: [
                    Center(
                      child: ChoiceChip(
                        label: Text(l10n.t('all_topics')),
                        selected: widget.activeTopicId == 0,
                        onSelected: (_) => widget.onSelectTopic(0),
                      ),
                    ),
                    for (final topic in widget.info.topics) ...[
                      const SizedBox(width: Insets.sm),
                      Center(
                        child: ChoiceChip(
                          label: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 200),
                            child: Text(
                              '${topic.iconEmoji.isNotEmpty ? '${topic.iconEmoji} ' : ''}${topic.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          selected: widget.activeTopicId == topic.id,
                          onSelected: (_) => widget.onSelectTopic(topic.id),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            AnimatedSize(
              duration: Motion.medium,
              curve: Motion.curve,
              alignment: Alignment.topCenter,
              child: _searchOpen
                  ? _buildSearchPanel(theme, l10n)
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _e2eeButton(ChatL10n l10n, ChatColors colors, bool enabled) {
    return IconButton(
      tooltip: l10n.t(enabled ? 'e2ee_on' : 'e2ee_off'),
      icon: Icon(
        enabled ? Icons.lock_rounded : Icons.lock_open_rounded,
        color: enabled ? colors.success : null,
      ),
      onPressed: widget.onConfigureE2ee,
    );
  }

  Widget _buildTitleBlock(ThemeData theme) {
    final l10n = widget.l10n;
    final typing = widget.typingSender;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.chat.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium,
        ),
        AnimatedSwitcher(
          duration: Motion.fast,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previous, ?current],
          ),
          child: typing != null
              ? Row(
                  key: const ValueKey(true),
                  children: [
                    TypingDots(
                      color: ChatColors.of(context).accentText,
                      size: 4,
                    ),
                    const SizedBox(width: Insets.xs + 2),
                    Flexible(
                      child: Text(
                        '$typing ${l10n.t('is_typing')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: ChatColors.of(context).accentText,
                        ),
                      ),
                    ),
                  ],
                )
              : Text(
                  _chatSubtitle(),
                  key: const ValueKey(false),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
        ),
      ],
    );
  }

  Widget _buildSearchPanel(ThemeData theme, ChatL10n l10n) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.md, 0, Insets.md, Insets.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _searchCtrl,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.t('search_messages'),
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(Insets.md),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : null,
            ),
            onSubmitted: _runSearch,
          ),
          if (_searchMatches.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 188),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(top: Insets.xs),
                itemCount: _searchMatches.length,
                itemBuilder: (_, i) {
                  final m = _searchMatches[i];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.subdirectory_arrow_right_rounded,
                      color: ChatColors.of(context).muted,
                    ),
                    title: Text(
                      m.displayText.isNotEmpty
                          ? m.displayText
                          : l10n.mediaLabel(m.mediaType),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      [
                        if (m.senderName.isNotEmpty) m.senderName,
                        if (m.date > 0)
                          l10n.relativeListTime(
                            DateTime.fromMillisecondsSinceEpoch(m.date * 1000),
                          ),
                      ].join(', '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _scrollToMessage(m.id),
                  );
                },
              ),
            )
          else if (_searchedOnce && !_searching)
            Padding(
              padding: const EdgeInsets.only(top: Insets.sm),
              child: Row(
                children: [
                  Icon(
                    Icons.search_off_rounded,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: Insets.sm),
                  Expanded(
                    child: Text(
                      '${l10n.t('no_search_matches')} ${l10n.t('no_search_matches_hint')}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Whether [next] continues the visual group started by [msg] (same side,
  /// same sender, same day, within five minutes).
  bool _continues(ChatMessage msg, ChatMessage next) =>
      !msg.isService &&
      !next.isService &&
      _sameDay(msg.date, next.date) &&
      msg.out == next.out &&
      msg.senderId == next.senderId &&
      (next.date - msg.date).abs() < 300;

  Widget _buildTimeline(ChatL10n l10n) {
    final width = MediaQuery.sizeOf(context).width;
    final bubbleMax = (width * 0.78).clamp(220.0, 560.0);
    final msgs = widget.messages;
    return Stack(
      children: [
        Scrollbar(
          controller: _scrollCtrl,
          child: ListView.builder(
            controller: _scrollCtrl,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              Insets.sm,
              Insets.md,
              Insets.sm,
              Insets.lg,
            ),
            itemCount: msgs.length + (widget.hasMore ? 1 : 0),
            itemBuilder: (ctx, index) {
              if (widget.hasMore && index == 0) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: Insets.md),
                    child: AnimatedSwitcher(
                      duration: Motion.fast,
                      child: widget.loadingMessages
                          ? const Padding(
                              padding: EdgeInsets.all(Insets.md),
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                ),
                              ),
                            )
                          : _LoadOlderButton(
                              label: l10n.t('load_older'),
                              onPressed: widget.onLoadOlder,
                            ),
                    ),
                  ),
                );
              }
              final msgIndex = widget.hasMore ? index - 1 : index;
              final msg = msgs[msgIndex];
              final prev = msgIndex > 0 ? msgs[msgIndex - 1] : null;
              final next = msgIndex + 1 < msgs.length
                  ? msgs[msgIndex + 1]
                  : null;
              final showDate = prev == null || !_sameDay(prev.date, msg.date);
              final grouped =
                  prev != null && !showDate && _continues(prev, msg);
              final tail = next == null || !_continues(msg, next);
              // GlobalKeys must be unique: only the first copy of an id gets one.
              final firstOfId =
                  msgs.indexWhere((m) => m.id == msg.id) == msgIndex;
              return KeyedSubtree(
                key: firstOfId ? _keyFor(msg.id) : null,
                child: Column(
                  children: [
                    if (showDate) _buildDatePill(msg.date),
                    _buildMessageRow(
                      msg,
                      bubbleMax,
                      grouped: grouped,
                      tail: tail,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Positioned(
          right: Insets.lg,
          bottom: Insets.md,
          child: ValueListenableBuilder<bool>(
            valueListenable: _showJump,
            builder: (context, show, _) => AnimatedScale(
              scale: show ? 1 : 0,
              duration: Motion.medium,
              curve: Motion.curve,
              child: FloatingActionButton.small(
                heroTag: null,
                tooltip: l10n.t('jump_to_latest'),
                onPressed: show ? _animateToLatest : null,
                shape: CircleBorder(
                  side: BorderSide(color: ChatColors.of(context).line),
                ),
                backgroundColor: ChatColors.of(context).ground,
                child: const Icon(Icons.keyboard_arrow_down_rounded),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDatePill(int epochSec) {
    if (epochSec <= 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final label = widget.l10n.dayLabel(
      DateTime.fromMillisecondsSinceEpoch(epochSec * 1000),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Insets.lg,
        Insets.lg,
        Insets.lg,
        Insets.sm,
      ),
      child: Center(
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            color: ChatColors.of(context).muted,
          ),
        ),
      ),
    );
  }

  Widget _buildMessageRow(
    ChatMessage msg,
    double bubbleMax, {
    bool grouped = false,
    bool tail = true,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chatColors = ChatColors.of(context);
    final l10n = widget.l10n;
    final dark = theme.brightness == Brightness.dark;

    if (msg.isService) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Insets.sm),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.xl),
            child: Text(
              l10n.serverText(
                msg.displayText.isNotEmpty
                    ? msg.displayText
                    : msg.serviceAction,
              ),
              style: theme.textTheme.bodySmall,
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
    final read = msg.id <= widget.chat.readOutboxMaxId;
    final jumbo =
        !msg.hasMedia &&
        !isEncrypted &&
        msg.replyPreview == null &&
        msg.fwdFromName.isEmpty &&
        isJumboEmoji(msg.displayText);

    final ink = isOut
        ? _BubbleInk(
            fg: chatColors.onOwn,
            muted: chatColors.onOwnMuted,
            fill: Colors.white.withValues(alpha: 0.16),
            accent: Colors.white,
          )
        : _BubbleInk(
            fg: scheme.onSurface,
            muted: chatColors.muted,
            fill: dark
                ? Colors.white.withValues(alpha: 0.07)
                : Colors.black.withValues(alpha: 0.05),
            accent: chatColors.accentText,
          );
    final metaInk = jumbo
        ? _BubbleInk(
            fg: scheme.onSurface,
            muted: chatColors.muted,
            fill: chatColors.surface,
            accent: chatColors.accentText,
          )
        : ink;

    final senderColor = NoemtChatTheme.senderTextColor(
      theme.brightness,
      msg.senderId.isNotEmpty ? msg.senderId : msg.senderName,
      hexOverride: msg.senderColor,
    );

    final metaStyle = theme.textTheme.labelSmall?.copyWith(
      color: metaInk.muted,
      fontSize: 11.5,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final meta = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (isEncrypted)
          Padding(
            padding: const EdgeInsets.only(right: Insets.xs),
            child: Icon(
              decrypted != null ? Icons.lock_rounded : Icons.lock_outline,
              size: 12,
              color: isOut
                  ? metaInk.muted
                  : (decrypted != null
                        ? chatColors.success
                        : chatColors.warning),
            ),
          ),
        if (msg.edited)
          Padding(
            padding: const EdgeInsets.only(right: Insets.xs),
            child: Text(l10n.t('edited'), style: metaStyle),
          ),
        if (msg.date > 0)
          Text(
            l10n.time(DateTime.fromMillisecondsSinceEpoch(msg.date * 1000)),
            style: metaStyle,
          ),
        if (isOut) ...[
          const SizedBox(width: Insets.xs),
          Icon(
            read ? Icons.done_all_rounded : Icons.done_rounded,
            size: 15,
            color: jumbo
                ? (read ? chatColors.accentText : chatColors.muted)
                : (read ? metaInk.fg : metaInk.muted),
          ),
        ],
      ],
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isOut && isGroupLike && !grouped && msg.senderName.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.xxs),
            child: Text(
              msg.senderName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: senderColor,
              ),
            ),
          ),
        if (msg.fwdFromName.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.shortcut_rounded, size: 14, color: ink.muted),
                const SizedBox(width: Insets.xs),
                Flexible(
                  child: Text(
                    '${l10n.t('forwarded_from')} ${msg.fwdFromName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: ink.muted,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (msg.replyPreview != null) _buildReplyQuote(msg.replyPreview!, ink),
        if (msg.hasMedia) _buildMediaContent(msg, ink),
        if (isEncrypted)
          _buildEncryptedBody(decrypted, ink)
        else if (msg.displayText.isNotEmpty)
          Text(
            msg.displayText,
            style: jumbo
                ? const TextStyle(fontSize: 44, height: 1.15)
                : theme.textTheme.bodyLarge?.copyWith(color: ink.fg),
          ),
        if (msg.reactions.isNotEmpty) ...[
          const SizedBox(height: Insets.xs + 2),
          Wrap(
            spacing: Insets.xs,
            runSpacing: Insets.xs,
            children: [
              for (final r in msg.reactions)
                _ReactionChip(
                  label: '${r.displayLabel} ${r.count}',
                  chosen: r.chosen,
                  ink: metaInk,
                  onTap: widget.chat.readOnly
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          _toggleReaction(msg, r.emoji);
                        },
                ),
            ],
          ),
        ],
        const SizedBox(height: Insets.xxs),
        Align(alignment: Alignment.centerRight, widthFactor: 1, child: meta),
      ],
    );

    final Widget bubble;
    if (jumbo) {
      bubble = Padding(
        padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
        child: content,
      );
    } else {
      final side = highlighted
          ? BorderSide(
              color: isOut ? scheme.onSurface : chatColors.accentText,
              width: 2,
            )
          : BorderSide.none;
      bubble = AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.curve,
        padding: const EdgeInsets.fromLTRB(
          Insets.md,
          Insets.sm,
          Insets.md,
          Insets.xs + 2,
        ),
        decoration: ShapeDecoration(
          color: isOut
              ? chatColors.own
              : (highlighted ? chatColors.selection : chatColors.surface),
          shape: BubbleBorder(
            outgoing: isOut,
            tail: tail,
            joinTop: grouped,
            joinBottom: !tail,
            side: side,
          ),
        ),
        child: content,
      );
    }

    final interactive = GestureDetector(
      onLongPress: () => _showMessageActions(msg),
      onDoubleTap: widget.chat.readOnly || widget.availableReactions.isEmpty
          ? null
          : () {
              HapticFeedback.selectionClick();
              _toggleReaction(msg, widget.availableReactions.first);
            },
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: bubbleMax),
        child: bubble,
      ),
    );

    final showAvatarColumn = !isOut && isGroupLike;
    final row = Padding(
      padding: EdgeInsets.only(top: grouped ? Insets.xxs : Insets.sm),
      child: Row(
        mainAxisAlignment: isOut
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (showAvatarColumn) ...[
            // Only the last bubble of a run shows the face; earlier ones keep
            // the column so the run stays aligned.
            if (tail)
              ChatAvatar(
                title: msg.senderName.isNotEmpty ? msg.senderName : '?',
                seed: msg.senderId.isNotEmpty ? msg.senderId : msg.senderName,
                imageUrl: msg.senderId.isNotEmpty
                    ? '${widget.origin}/api/avatar/${Uri.encodeComponent(msg.senderId)}'
                    : null,
                headers: widget.api.auth.authHeaders(),
                radius: 14,
              )
            else
              const SizedBox(width: 28),
            const SizedBox(width: Insets.sm),
          ],
          Flexible(child: interactive),
        ],
      ),
    );

    if (widget.chat.readOnly) return row;
    return _SwipeToReply(
      replyLabel: l10n.t('reply'),
      onReply: () {
        setState(() {
          _editing = null;
          _replyTo = msg;
        });
        _inputFocus.requestFocus();
      },
      child: row,
    );
  }

  Widget _buildReplyQuote(ReplyPreview reply, _BubbleInk ink) {
    final theme = Theme.of(context);
    final text = reply.text.isNotEmpty
        ? widget.l10n.serverText(reply.text)
        : (reply.mediaType.isNotEmpty
              ? widget.l10n.mediaLabel(reply.mediaType)
              : '');
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.xs + 2),
      child: Material(
        color: ink.fill,
        borderRadius: BorderRadius.circular(Radii.sm),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: reply.id > 0 ? () => _scrollToMessage(reply.id) : null,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 3, color: ink.accent),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Insets.sm,
                      Insets.xs + 1,
                      Insets.md,
                      Insets.xs + 1,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (reply.senderName.isNotEmpty)
                          Text(
                            widget.l10n.serverText(reply.senderName),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: ink.accent,
                            ),
                          ),
                        if (text.isNotEmpty)
                          Text(
                            text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: ink.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEncryptedBody(String? decrypted, _BubbleInk ink) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);
    if (decrypted != null) {
      return Text(
        decrypted,
        style: theme.textTheme.bodyLarge?.copyWith(color: ink.fg),
      );
    }
    final warning = ChatColors.of(context).warning;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Insets.sm,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: ink.accent == Colors.white ? ink.fg : warning,
            ),
            const SizedBox(width: Insets.xs + 2),
            Flexible(
              child: Text(
                l10n.t('e2ee_locked'),
                style: theme.textTheme.bodyMedium?.copyWith(color: ink.muted),
              ),
            ),
          ],
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: ink.accent,
            padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
          ),
          onPressed: widget.onConfigureE2ee,
          child: Text(l10n.t('e2ee_unlock')),
        ),
      ],
    );
  }

  /// Size for a photo preview that keeps the real aspect ratio, so the bubble
  /// does not jump when the image arrives.
  static Size _photoSize(ChatMessage msg, double maxSide) {
    final w = msg.mediaWidth;
    final h = msg.mediaHeight;
    if (w <= 0 || h <= 0) return Size(maxSide, maxSide * 0.75);
    final scale = maxSide / (w > h ? w : h);
    return Size(
      (w * scale).clamp(96.0, maxSide),
      (h * scale).clamp(96.0, maxSide),
    );
  }

  static String _fileSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _buildMediaContent(ChatMessage msg, _BubbleInk ink) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);
    final subtle = ChatColors.of(context).surface;
    final headers = widget.api.auth.authHeaders();

    if (msg.mediaType == 'photo' || msg.mediaType == 'sticker') {
      final isSticker = msg.mediaType == 'sticker';
      final size = isSticker ? const Size(160, 160) : _photoSize(msg, 260);
      final fallback = Container(
        width: size.width,
        height: size.height,
        color: isSticker ? Colors.transparent : ink.fill,
        alignment: Alignment.center,
        child: isSticker && msg.stickerEmoji.isNotEmpty
            ? Text(msg.stickerEmoji, style: const TextStyle(fontSize: 56))
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSticker
                        ? Icons.emoji_emotions_outlined
                        : Icons.broken_image_outlined,
                    color: ink.muted,
                  ),
                  const SizedBox(height: Insets.xs),
                  Text(
                    l10n.mediaLabel(msg.mediaType),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: ink.muted,
                    ),
                  ),
                ],
              ),
      );
      final image = CachedNetworkImage(
        imageUrl: msg.mediaUrl(
          widget.chat.chatId,
          thumb: !isSticker,
          origin: widget.origin,
        ),
        httpHeaders: headers,
        width: size.width,
        height: size.height,
        fit: isSticker ? BoxFit.contain : BoxFit.cover,
        fadeInDuration: Motion.fast,
        placeholder: (_, _) => Container(
          width: size.width,
          height: size.height,
          color: isSticker ? Colors.transparent : subtle,
        ),
        errorWidget: (_, _, _) => fallback,
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: Insets.xs + 2),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.sm),
          child: isSticker
              ? image
              : Semantics(
                  image: true,
                  button: true,
                  label: l10n.t('photo'),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => _openPhotoViewer(msg),
                      child: Hero(tag: _photoHeroTag(msg), child: image),
                    ),
                  ),
                ),
        ),
      );
    }

    if (msg.mediaType == 'voice' || msg.mediaType == 'audio') {
      final playing = _playingMsgId == msg.id && _isPlayingAudio;
      final durText = ChatL10n.duration(
        Duration(milliseconds: (msg.mediaDuration * 1000).round()),
      );
      final onOwn = ink.accent == Colors.white;
      return Padding(
        padding: const EdgeInsets.only(bottom: Insets.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _PlayButton(
              playing: playing,
              tooltip: l10n.t(playing ? 'pause' : 'play'),
              inverted: onOwn,
              onPressed: () => _toggleVoicePlay(msg),
            ),
            const SizedBox(width: Insets.sm + 2),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (msg.mediaType == 'audio' && msg.fileName.isNotEmpty)
                    Text(
                      msg.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: ink.fg,
                      ),
                    )
                  else
                    _Waveform(
                      seed: msg.id,
                      active: playing,
                      color: ink.accent,
                      idle: onOwn
                          ? Colors.white.withValues(alpha: 0.45)
                          : ink.muted.withValues(alpha: 0.45),
                    ),
                  const SizedBox(height: Insets.xxs),
                  Text(
                    msg.mediaType == 'audio'
                        ? durText
                        : '${l10n.mediaLabel(msg.mediaType)}, $durText',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: ink.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Video / GIF / document card
    final icon = switch (msg.mediaType) {
      'video' || 'round' => Icons.play_circle_rounded,
      'gif' => Icons.gif_box_rounded,
      'location' => Icons.place_rounded,
      'contact' => Icons.person_rounded,
      'poll' => Icons.poll_rounded,
      _ => Icons.description_rounded,
    };
    final size = _fileSize(msg.fileSize);
    final onOwn = ink.accent == Colors.white;
    final accent = ChatColors.of(context).accent;
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.xs + 2),
      child: Container(
        padding: const EdgeInsets.all(Insets.sm),
        decoration: BoxDecoration(
          color: ink.fill,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: onOwn ? Colors.white : accent,
                borderRadius: BorderRadius.circular(Radii.sm),
              ),
              child: Icon(icon, size: 22, color: onOwn ? accent : Colors.white),
            ),
            const SizedBox(width: Insets.md),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    msg.fileName.isNotEmpty
                        ? msg.fileName
                        : l10n.mediaLabel(msg.mediaType),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: ink.fg,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (size.isNotEmpty)
                    Text(
                      size,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: ink.muted,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(ThemeData theme, ChatL10n l10n, bool e2eeOn) {
    final chatColors = ChatColors.of(context);
    final hasContext =
        _replyTo != null || _editing != null || _attachment != null;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Insets.xs,
          Insets.sm,
          Insets.sm,
          Insets.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSize(
              duration: Motion.medium,
              curve: Motion.curve,
              alignment: Alignment.bottomCenter,
              child: hasContext
                  ? _buildComposerContext(theme, l10n)
                  : const SizedBox(width: double.infinity),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                PopupMenuButton<String>(
                  tooltip: l10n.t('attach_file'),
                  enabled: !_sending,
                  icon: Icon(Icons.add_rounded, color: chatColors.muted),
                  onSelected: (value) {
                    if (value == 'file') {
                      _pickAttachment();
                    } else if (value == 'audio') {
                      _pickAttachment(audioOnly: true);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'file',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.attach_file_rounded),
                        title: Text(l10n.t('attach_file')),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'audio',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.audio_file_outlined),
                        title: Text(l10n.t('voice_pick_file')),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: TextField(
                    controller: _inputCtrl,
                    focusNode: _inputFocus,
                    minLines: 1,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.send,
                    onChanged: _onInputChanged,
                    onSubmitted: (_) => _send(),
                    style: theme.textTheme.bodyLarge,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l10n.t(
                        e2eeOn ? 'message_hint_e2ee' : 'message_hint',
                      ),
                      prefixIcon: e2eeOn
                          ? Icon(
                              Icons.lock_rounded,
                              size: 16,
                              color: chatColors.success,
                            )
                          : null,
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 44,
                      ),
                      suffixIcon: IconButton(
                        tooltip: l10n.t('stickers_emoji'),
                        onPressed: _sending ? null : _openStickerSheet,
                        icon: Icon(
                          Icons.emoji_emotions_outlined,
                          color: chatColors.muted,
                        ),
                      ),
                      contentPadding: EdgeInsets.fromLTRB(
                        e2eeOn ? 0 : Insets.lg,
                        Insets.md,
                        0,
                        Insets.md,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Insets.sm),
                ListenableBuilder(
                  listenable: _inputCtrl,
                  builder: (context, _) {
                    final canSend =
                        _inputCtrl.text.trim().isNotEmpty ||
                        _attachment != null;
                    final Widget button;
                    if (_sending) {
                      button = const SizedBox(
                        key: ValueKey('sending'),
                        width: 44,
                        height: 44,
                        child: Padding(
                          padding: EdgeInsets.all(Insets.md),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    } else if (canSend || _editing != null) {
                      button = _RoundAction(
                        key: const ValueKey('send'),
                        tooltip: l10n.t('send_message'),
                        icon: _editing != null
                            ? Icons.check_rounded
                            : Icons.arrow_upward_rounded,
                        onPressed: canSend ? _send : null,
                        filled: true,
                      );
                    } else {
                      button = _RoundAction(
                        key: const ValueKey('mic'),
                        tooltip: l10n.t('send_voice'),
                        icon: Icons.mic_none_rounded,
                        onPressed: _recordVoice,
                        filled: false,
                      );
                    }
                    return AnimatedSwitcher(
                      duration: Motion.fast,
                      child: button,
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposerContext(ThemeData theme, ChatL10n l10n) {
    final IconData icon;
    final String label;
    final String detail;
    if (_editing != null) {
      icon = Icons.edit_outlined;
      label = l10n.t('editing_message');
      detail = _decryptedFor(_editing!) ?? _editing!.displayText;
    } else if (_attachment != null) {
      icon = Icons.attach_file_rounded;
      label = l10n.t('attachment_ready');
      detail = '${_attachment!.name}, ${_fileSize(_attachment!.bytes.length)}';
    } else {
      icon = Icons.reply_rounded;
      label =
          '${l10n.t('replying_to')} ${_replyTo!.senderName.isNotEmpty ? _replyTo!.senderName : l10n.t('you')}';
      detail =
          _decryptedFor(_replyTo!) ??
          (_replyTo!.displayText.isNotEmpty
              ? _replyTo!.displayText
              : l10n.mediaLabel(_replyTo!.mediaType));
    }
    final colors = ChatColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Insets.md, 0, 0, Insets.sm),
      child: Row(
        children: [
          Icon(icon, size: 20, color: colors.accentText),
          const SizedBox(width: Insets.md),
          Container(width: 2, height: 34, color: colors.accent),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.accentText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail.isNotEmpty)
                  Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: l10n.t('cancel'),
            icon: Icon(Icons.close_rounded, size: 20, color: colors.muted),
            onPressed: () => setState(() {
              if (_editing != null) _inputCtrl.clear();
              _replyTo = null;
              _editing = null;
              _attachment = null;
            }),
          ),
        ],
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
            ? '${l10n.t('channel')}, $count ${l10n.t('subscribers_count')}'
            : l10n.t('channel'),
      ChatKind.group =>
        count > 0
            ? '${widget.chat.isForum ? l10n.t('forum') : l10n.t('group')}, $count ${l10n.t('members_count')}'
            : (widget.chat.isForum ? l10n.t('forum') : l10n.t('group')),
    };
  }

  bool _sameDay(int aSec, int bSec) {
    final a = DateTime.fromMillisecondsSinceEpoch(aSec * 1000);
    final b = DateTime.fromMillisecondsSinceEpoch(bSec * 1000);
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

/// Large, touch-friendly emoji button (48 dp) for reactions and quick emoji.
class _ReactionButton extends StatelessWidget {
  const _ReactionButton({
    required this.emoji,
    required this.onTap,
    this.chosen = false,
  });

  final String emoji;
  final VoidCallback onTap;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final colors = ChatColors.of(context);
    return Padding(
      padding: const EdgeInsets.all(Insets.xxs),
      child: Material(
        color: chosen ? colors.selection : Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Text(emoji, style: const TextStyle(fontSize: 26)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Recording sheet with a running timer and a pulsing mic.
class _RecordingSheet extends StatefulWidget {
  const _RecordingSheet({required this.l10n, required this.started});

  final ChatL10n l10n;
  final DateTime started;

  @override
  State<_RecordingSheet> createState() => _RecordingSheetState();
}

class _RecordingSheetState extends State<_RecordingSheet> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = widget.l10n;
    final elapsed = DateTime.now().difference(widget.started);
    final colors = ChatColors.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.error,
              ),
              child: const Icon(
                Icons.mic_rounded,
                size: 30,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: Insets.lg),
            Text(
              ChatL10n.duration(elapsed),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w400,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: Insets.xs),
            Text(
              l10n.t('recording_voice'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.muted),
            ),
            const SizedBox(height: Insets.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: Text(l10n.t('cancel')),
                  ),
                ),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context, true);
                    },
                    icon: const Icon(Icons.send_rounded),
                    label: Text(
                      l10n.t('voice_send'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen zoomable photo with a hero transition from the bubble.
class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({
    required this.heroTag,
    required this.url,
    required this.placeholderUrl,
    required this.headers,
    required this.closeLabel,
  });

  final String heroTag;
  final String url;
  final String placeholderUrl;
  final Map<String, String> headers;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: NoemtChatTheme.overlayStyle(Brightness.dark),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTap: () => Navigator.of(context).maybePop(),
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Hero(
                    tag: heroTag,
                    child: CachedNetworkImage(
                      imageUrl: url,
                      httpHeaders: headers,
                      fit: BoxFit.contain,
                      fadeInDuration: Motion.fast,
                      placeholder: (_, _) => Stack(
                        alignment: Alignment.center,
                        children: [
                          CachedNetworkImage(
                            imageUrl: placeholderUrl,
                            httpHeaders: headers,
                            fit: BoxFit.contain,
                          ),
                          const CircularProgressIndicator(color: Colors.white),
                        ],
                      ),
                      errorWidget: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white70,
                        size: 48,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(Insets.sm),
                  child: IconButton.filled(
                    tooltip: closeLabel,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Text/icon colours for content inside a bubble (white on cobalt own
/// bubbles, theme colours on others' bubbles).
class _BubbleInk {
  const _BubbleInk({
    required this.fg,
    required this.muted,
    required this.fill,
    required this.accent,
  });

  final Color fg;
  final Color muted;
  final Color fill;
  final Color accent;
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    required this.label,
    required this.chosen,
    required this.ink,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final _BubbleInk ink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: chosen ? ink.accent.withValues(alpha: 0.18) : ink.fill,
      shape: StadiumBorder(
        side: chosen
            ? BorderSide(color: ink.accent, width: 1)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Insets.sm + 1,
            vertical: Insets.xxs + 1,
          ),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: ink.fg),
          ),
        ),
      ),
    );
  }
}

/// Drag a message to the left to reply. The reply glyph grows in behind the
/// bubble; releasing past the threshold triggers [onReply] with a haptic tick.
class _SwipeToReply extends StatefulWidget {
  const _SwipeToReply({
    required this.child,
    required this.onReply,
    required this.replyLabel,
  });

  final Widget child;
  final VoidCallback onReply;
  final String replyLabel;

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const _max = 80.0;
  static const _trigger = 56.0;

  double _dx = 0;
  double _from = 0;
  bool _armed = false;

  late final AnimationController _back =
      AnimationController(
        vsync: this,
        duration: Motion.medium,
      )..addListener(() {
        setState(() => _dx = _from * (1 - Motion.curve.transform(_back.value)));
      });

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    _back.stop();
    setState(() {
      _dx = (_dx + d.delta.dx).clamp(-_max, 0.0);
      final armed = -_dx >= _trigger;
      if (armed && !_armed) HapticFeedback.selectionClick();
      _armed = armed;
    });
  }

  void _release() {
    if (_armed) widget.onReply();
    _armed = false;
    _from = _dx;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ChatColors.of(context);
    final progress = (-_dx / _trigger).clamp(0.0, 1.0);
    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: widget.replyLabel): widget.onReply,
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: _update,
        onHorizontalDragEnd: (_) => _release(),
        onHorizontalDragCancel: _release,
        child: Stack(
          alignment: Alignment.centerRight,
          children: [
            if (_dx != 0)
              Positioned(
                right: Insets.md,
                child: Opacity(
                  opacity: progress,
                  child: Transform.scale(
                    scale: 0.55 + 0.45 * progress,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _armed ? colors.accent : colors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.reply_rounded,
                        size: 20,
                        color: _armed ? Colors.white : colors.muted,
                      ),
                    ),
                  ),
                ),
              ),
            Transform.translate(offset: Offset(_dx, 0), child: widget.child),
          ],
        ),
      ),
    );
  }
}

class _LoadOlderButton extends StatelessWidget {
  const _LoadOlderButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(onPressed: onPressed, child: Text(label));
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({
    required this.playing,
    required this.tooltip,
    required this.inverted,
    required this.onPressed,
  });

  final bool playing;
  final String tooltip;

  /// White disc with a cobalt glyph (used on own bubbles).
  final bool inverted;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = ChatColors.of(context).accent;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: inverted ? Colors.white : accent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 26,
                color: inverted ? accent : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Decorative, deterministic waveform for voice messages (the server sends no
/// peaks). Lights up while the message is playing.
class _Waveform extends StatelessWidget {
  const _Waveform({
    required this.seed,
    required this.active,
    required this.color,
    required this.idle,
  });

  final int seed;
  final bool active;
  final Color color;
  final Color idle;

  static const _bars = 26;

  @override
  Widget build(BuildContext context) {
    var x = (seed * 2654435761) & 0x7FFFFFFF;
    final heights = <double>[];
    for (var i = 0; i < _bars; i++) {
      x = (x * 1103515245 + 12345) & 0x7FFFFFFF;
      final envelope = 0.45 + 0.55 * (1 - ((i - _bars / 2).abs() / _bars));
      heights.add((0.25 + (x % 1000) / 1000 * 0.75) * envelope);
    }
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Fewer bars when the bubble is narrow (large text, small phones).
          final count = constraints.maxWidth.isFinite
              ? (constraints.maxWidth / 4.6).floor().clamp(6, _bars)
              : _bars;
          return SizedBox(
            height: 24,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (var i = 0; i < count; i++)
                  AnimatedContainer(
                    duration: Motion.medium,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    width: 2.6,
                    height: 4 + heights[i] * 20,
                    decoration: BoxDecoration(
                      color: active ? color : idle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Composer action: a filled cobalt circle for "send", a plain icon for
/// "record".
class _RoundAction extends StatelessWidget {
  const _RoundAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    required this.filled,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final colors = ChatColors.of(context);
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: filled
              ? (enabled ? colors.accent : colors.surface)
              : Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                icon,
                size: 24,
                color: filled
                    ? (enabled ? Colors.white : colors.muted)
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
