import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/chat_api.dart';
import '../auth/chat_auth.dart';
import '../crypto/chat_e2ee.dart';
import '../i18n/chat_l10n.dart';
import '../i18n/chat_errors.dart';
import '../models/chat_models.dart';
import '../services/chat_notifications.dart';
import '../services/chat_ws_service.dart';
import '../theme.dart';
import 'conversation_pane.dart';
import 'room_info_panel.dart';
import 'settings_sheet.dart';
import 'widgets/chat_avatar.dart';

class ChatHomeScreen extends StatefulWidget {
  const ChatHomeScreen({
    super.key,
    required this.api,
    required this.auth,
    required this.e2ee,
    required this.session,
    required this.l10n,
    required this.themeMode,
    required this.languageOverride,
    required this.onThemeModeChanged,
    required this.onLanguageChanged,
    required this.onSessionChanged,
    this.wsService,
    this.enableLiveSocket = true,
  });

  final ChatApi api;
  final ChatAuthClient auth;
  final ChatE2eeService e2ee;
  final ChatSession session;
  final ChatL10n l10n;
  final ThemeMode themeMode;
  final String? languageOverride;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<String?> onLanguageChanged;
  final ValueChanged<ChatSession?> onSessionChanged;
  final ChatWsService? wsService;
  final bool enableLiveSocket;

  @override
  State<ChatHomeScreen> createState() => _ChatHomeScreenState();
}

class _ChatHomeScreenState extends State<ChatHomeScreen>
    with WidgetsBindingObserver {
  final _searchCtrl = TextEditingController();

  late final ChatWsService _ws =
      widget.wsService ?? ChatWsService(auth: widget.auth);
  late final bool _ownsWs = widget.wsService == null;
  StreamSubscription<ChatWsEvent>? _wsEventSub;
  StreamSubscription<WsConnectionState>? _wsStateSub;
  WsConnectionState _wsState = WsConnectionState.disconnected;

  ChatFilter _filter = ChatFilter.all;
  String _searchQuery = '';
  bool _loadingChats = true;
  String? _chatsError;
  String? _messagesError;
  int _selectionVersion = 0;
  StreamSubscription<String>? _notificationSub;
  List<ChatDialog> _chats = const [];
  List<ChatDialog> _archivedChats = const [];
  List<String> _availableReactions = const [
    '👍',
    '❤',
    '😂',
    '🔥',
    '🎉',
    '😢',
    '🙏',
    '👀',
  ];

  ChatDialog? _activeChat;
  int _activeTopicId = 0;
  List<ChatMessage> _messages = const [];
  bool _hasMore = false;
  bool _loadingMessages = false;
  ChatInfoBundle _activeInfo = const ChatInfoBundle();
  bool _loadingInfo = false;
  bool _infoOpen = false;
  E2eeStatus _activeE2ee = const E2eeStatus();

  // chatKey -> senderName currently typing
  final Map<String, String> _typingByChat = {};
  final Map<String, Timer> _typingTimers = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notificationSub = ChatNotifications.instance.taps.listen(
      _openNotification,
    );
    _loadInitial();
    if (widget.enableLiveSocket) {
      _wsEventSub = _ws.events.listen(_handleWsEvent);
      _wsStateSub = _ws.connectionState.listen((st) {
        if (mounted) setState(() => _wsState = st);
      });
      _ws.start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSub?.cancel();
    _searchCtrl.dispose();
    _wsEventSub?.cancel();
    _wsStateSub?.cancel();
    for (final t in _typingTimers.values) {
      t.cancel();
    }
    if (_ownsWs) _ws.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _ws.reconnectNow();
      unawaited(_refreshChats());
      if (_activeChat != null) {
        unawaited(_selectChat(_activeChat!, topicId: _activeTopicId));
      }
    }
  }

  void _openNotification(String key) {
    final chat = _findChatByKey(key);
    if (chat != null) unawaited(_selectChat(chat));
  }

  Future<void> _loadInitial() async {
    await Future.wait([_refreshChats(), _loadReactions()]);
    if (mounted) {
      final key = ChatNotifications.instance.takeLaunchChatKey();
      if (key != null) _openNotification(key);
    }
  }

  Future<void> _loadReactions() async {
    final reactions = await widget.api.fetchAvailableReactions();
    if (mounted && reactions.isNotEmpty) {
      setState(() => _availableReactions = reactions);
    }
  }

  Future<void> _refreshChats() async {
    setState(() {
      _loadingChats = true;
      _chatsError = null;
    });
    try {
      final wantArchived = _filter == ChatFilter.archived;
      final items = await widget.api.fetchChats(archived: wantArchived);
      if (!mounted) return;
      setState(() {
        if (wantArchived) {
          _archivedChats = items;
        } else {
          _chats = items;
        }
        if (_activeChat != null) {
          final updated = items
              .where((c) => c.key == _activeChat!.key)
              .firstOrNull;
          if (updated != null) _activeChat = updated;
        }
        _loadingChats = false;
      });
    } on UnauthorizedException {
      await widget.auth.clearLocal();
      if (mounted) widget.onSessionChanged(null);
    } on TelegramUnauthorizedException {
      if (mounted) {
        widget.onSessionChanged(widget.session.copyWith(tgAuthorized: false));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingChats = false);
        _chatsError = describeError(e, widget.l10n);
      }
    }
  }

  Future<void> _selectChat(ChatDialog chat, {int topicId = 0}) async {
    final version = ++_selectionVersion;
    setState(() {
      _messagesError = null;
      _activeChat = chat;
      _activeE2ee = const E2eeStatus();
      _activeTopicId = topicId;
      _messages = const [];
      _hasMore = false;
      _loadingMessages = true;
      _activeInfo = ChatInfoBundle(
        description: chat.description,
        membersCount: chat.membersCount,
        call: GroupCallState(active: chat.hasActiveCall),
      );
      _loadingInfo = true;
    });

    await widget.e2ee.loadChatKey(chat.key);
    unawaited(ChatNotifications.instance.cancelForChat(chat.key));
    final effectiveThreadId = topicId > 0 ? topicId : chat.threadId;

    try {
      final encryption = await widget.api.fetchE2eeStatus(
        chat.chatId,
        threadId: effectiveThreadId,
      );
      if (!mounted || version != _selectionVersion) return;
      setState(() => _activeE2ee = encryption);
      final msgRes = await widget.api.fetchMessages(
        chat.chatId,
        threadId: effectiveThreadId,
      );
      if (!mounted ||
          _activeChat?.key != chat.key ||
          version != _selectionVersion) {
        return;
      }
      setState(() {
        _messages = msgRes.messages;
        _hasMore = msgRes.hasMore;
        _loadingMessages = false;
      });
      if (chat.unreadCount > 0 || chat.unreadMark) {
        final maxId = msgRes.messages.isNotEmpty
            ? msgRes.messages.last.id
            : chat.topMessageId;
        unawaited(
          widget.api
              .markRead(
                chat.chatId,
                threadId: effectiveThreadId,
                maxId: maxId,
                waJid: chat.waJid,
              )
              .catchError((_) {}),
        );
        _updateChatByKey(
          chat.key,
          (c) => c.copyWith(unreadCount: 0, unreadMark: false),
        );
      }
    } on UnauthorizedException {
      await widget.auth.clearLocal();
      if (mounted) widget.onSessionChanged(null);
      return;
    } on TelegramUnauthorizedException {
      if (mounted) {
        widget.onSessionChanged(widget.session.copyWith(tgAuthorized: false));
      }
    } catch (e) {
      if (mounted && _activeChat?.key == chat.key) {
        setState(() {
          _loadingMessages = false;
          _messagesError = describeError(e, widget.l10n);
        });
      }
    }

    try {
      final info = await widget.api.fetchChatInfo(chat);
      if (!mounted ||
          _activeChat?.key != chat.key ||
          version != _selectionVersion) {
        return;
      }
      setState(() {
        _activeInfo = info;
        _loadingInfo = false;
      });
    } catch (_) {
      if (mounted && _activeChat?.key == chat.key) {
        setState(() => _loadingInfo = false);
      }
    }
  }

  Future<void> _loadOlderMessages() async {
    final chat = _activeChat;
    final version = _selectionVersion;
    if (chat == null || _messages.isEmpty || _loadingMessages) return;
    setState(() => _loadingMessages = true);
    try {
      final oldestId = _messages.first.id;
      final res = await widget.api.fetchMessages(
        chat.chatId,
        threadId: _activeTopicId > 0 ? _activeTopicId : chat.threadId,
        offsetId: oldestId,
      );
      if (!mounted ||
          _activeChat?.key != chat.key ||
          version != _selectionVersion) {
        return;
      }
      final existingIds = _messages.map((m) => m.id).toSet();
      final fresh = res.messages
          .where((m) => !existingIds.contains(m.id))
          .toList();
      setState(() {
        _messages = [...fresh, ..._messages];
        _hasMore = res.hasMore;
        _loadingMessages = false;
      });
    } catch (e) {
      if (mounted && version == _selectionVersion) {
        setState(() => _loadingMessages = false);
        _showSnack(describeError(e, widget.l10n));
      }
    }
  }

  void _handleWsEvent(ChatWsEvent event) {
    if (!mounted) return;
    switch (event) {
      case WsChatChanged():
        unawaited(_refreshChats());
      case WsE2eeStatus(:final chatId):
        if (_activeChat?.chatId == chatId) {
          unawaited(_selectChat(_activeChat!, topicId: _activeTopicId));
        }
      case WsNewMessage(:final chatId, :final threadId, :final message):
        final key = '$chatId:$threadId';
        final matchesActive =
            _activeChat != null &&
            _activeChat!.chatId == chatId &&
            (_activeChat!.threadId == threadId ||
                (_activeTopicId > 0 && _activeTopicId == threadId) ||
                (_activeChat!.threadId == 0 && _activeTopicId == 0));

        if (matchesActive) {
          if (!_messages.any((m) => m.id == message.id)) {
            setState(() => _messages = [..._messages, message]);
          }
          if (!message.out) {
            unawaited(
              widget.api
                  .markRead(
                    chatId,
                    threadId: threadId,
                    maxId: message.id,
                    waJid: _activeChat?.waJid,
                  )
                  .catchError((_) {}),
            );
          }
        } else if (!message.out) {
          final target = _findChatByKey(key) ?? _findChatByKey('$chatId:0');
          unawaited(
            ChatNotifications.instance.notifyIncoming(
              dedupeKey: '$key:${message.id}',
              chatKey: key,
              channelName: widget.l10n.t('app_title'),
              channelDescription: widget.l10n.t('notifications_description'),
              title:
                  target?.title ??
                  (message.senderName.isNotEmpty
                      ? message.senderName
                      : 'noemt Chat'),
              body: ChatE2eeService.isEncryptedText(message.displayText)
                  ? widget.l10n.t('e2ee_locked')
                  : (message.displayText.isNotEmpty
                        ? message.displayText
                        : widget.l10n.mediaLabel(message.mediaType)),
            ),
          );
        }

        _updateChatByKey(
          key,
          (c) => c.copyWith(
            lastMessage: message.displayText.isNotEmpty
                ? message.displayText
                : widget.l10n.mediaLabel(message.mediaType),
            date: message.date,
            topMessageId: message.id,
            unreadCount: matchesActive || message.out
                ? c.unreadCount
                : c.unreadCount + 1,
          ),
        );

      case WsEditMessage(:final chatId, :final message):
        if (_activeChat?.chatId == chatId) {
          setState(() {
            _messages = [
              for (final m in _messages) m.id == message.id ? message : m,
            ];
          });
        }

      case WsDeleteMessages(:final chatId, :final msgIds):
        if (chatId.isEmpty || _activeChat?.chatId == chatId) {
          final idSet = msgIds.toSet();
          setState(() {
            _messages = _messages.where((m) => !idSet.contains(m.id)).toList();
          });
        }

      case WsTyping(:final chatId, :final threadId, :final senderName):
        final key = '$chatId:$threadId';
        final display = senderName.isNotEmpty
            ? senderName
            : (_findChatByKey(key)?.title ?? '');
        if (display.isEmpty) return;
        _typingTimers[key]?.cancel();
        setState(() => _typingByChat[key] = display);
        _typingTimers[key] = Timer(const Duration(seconds: 5), () {
          if (!mounted) return;
          setState(() => _typingByChat.remove(key));
        });

      case WsReactions(:final chatId, :final msgId, :final reactions):
        if (_activeChat?.chatId == chatId) {
          setState(() {
            _messages = [
              for (final m in _messages)
                m.id == msgId ? m.copyWith(reactions: reactions) : m,
            ];
          });
        }

      case WsReadOutbox(:final chatId, :final threadId, :final maxId):
        _updateChatByKey(
          '$chatId:$threadId',
          (c) => c.copyWith(readOutboxMaxId: maxId),
        );

      case WsReadInbox(:final chatId, :final threadId, :final unreadCount):
        _updateChatByKey(
          '$chatId:$threadId',
          (c) => c.copyWith(unreadCount: unreadCount, unreadMark: false),
        );

      case WsUnreadMark(:final chatId, :final threadId, :final unread):
        _updateChatByKey(
          '$chatId:$threadId',
          (c) => c.copyWith(unreadMark: unread),
        );

      case WsPinsReordered(:final order):
        final orderMap = {for (var i = 0; i < order.length; i++) order[i]: i};
        setState(() {
          _chats = [
            for (final c in _chats)
              orderMap.containsKey(c.key)
                  ? c.copyWith(pinOrder: orderMap[c.key])
                  : c,
          ]..sort(_compareChats);
        });

      case WsCallUpdate(:final chatId, :final call):
        if (_activeChat?.chatId == chatId) {
          setState(() {
            _activeInfo = ChatInfoBundle(
              description: _activeInfo.description,
              membersCount: _activeInfo.membersCount,
              members: _activeInfo.members,
              topics: _activeInfo.topics,
              call: call,
            );
          });
        }
        _updateChatByKey(
          '$chatId:0',
          (c) => c.copyWith(hasActiveCall: call.active),
        );
    }
  }

  ChatDialog? _findChatByKey(String key) {
    for (final c in _chats) {
      if (c.key == key) return c;
    }
    for (final c in _archivedChats) {
      if (c.key == key) return c;
    }
    return null;
  }

  void _updateChatByKey(String key, ChatDialog Function(ChatDialog) transform) {
    setState(() {
      _chats = [for (final c in _chats) c.key == key ? transform(c) : c]
        ..sort(_compareChats);
      _archivedChats = [
        for (final c in _archivedChats) c.key == key ? transform(c) : c,
      ]..sort(_compareChats);
      if (_activeChat?.key == key) {
        _activeChat = transform(_activeChat!);
      }
    });
  }

  int _compareChats(ChatDialog a, ChatDialog b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    if (a.pinned && b.pinned) {
      final ao = a.pinOrder ?? 0x7FFFFFFF;
      final bo = b.pinOrder ?? 0x7FFFFFFF;
      if (ao != bo) return ao.compareTo(bo);
    }
    return b.date.compareTo(a.date);
  }

  List<ChatDialog> get _filteredChats {
    final source = _filter == ChatFilter.archived ? _archivedChats : _chats;
    final q = _searchQuery.trim().toLowerCase();
    return source.where((c) {
      final matchesFilter = switch (_filter) {
        ChatFilter.all || ChatFilter.archived => true,
        ChatFilter.dm => c.kind == ChatKind.dm,
        ChatFilter.group => c.kind == ChatKind.group,
        ChatFilter.wa => c.kind == ChatKind.wa,
        ChatFilter.channel => c.kind == ChatKind.channel,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return c.title.toLowerCase().contains(q) ||
          c.lastMessage.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _togglePin(ChatDialog chat) async {
    final next = !chat.pinned;
    try {
      await widget.api.setPinned(
        chat.chatId,
        threadId: chat.threadId,
        pinned: next,
      );
      _updateChatByKey(
        chat.key,
        (c) => c.copyWith(pinned: next, clearPinOrder: !next),
      );
    } catch (e) {
      _showSnack(describeError(e, widget.l10n));
    }
  }

  Future<void> _toggleArchive(ChatDialog chat) async {
    final next = !chat.archived;
    try {
      await widget.api.setArchived(
        chat.chatId,
        threadId: chat.threadId,
        archived: next,
      );
      await _refreshChats();
    } catch (e) {
      _showSnack(describeError(e, widget.l10n));
    }
  }

  Future<void> _renameChatDialog(ChatDialog chat) async {
    final l10n = widget.l10n;
    final ctrl = TextEditingController(text: chat.renamed ? chat.title : '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('rename_title')),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(hintText: l10n.t('rename_hint')),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: Text(l10n.t('save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null) return;
    try {
      await widget.api.renameChat(
        chat.chatId,
        threadId: chat.threadId,
        title: result.trim(),
      );
      await _refreshChats();
    } catch (e) {
      _showSnack(describeError(e, widget.l10n));
    }
  }

  Future<void> _configureE2ee(ChatDialog chat) async {
    final l10n = widget.l10n;
    E2eeStatus status;
    final threadId = _activeTopicId > 0 ? _activeTopicId : chat.threadId;
    try {
      status = await widget.api.fetchE2eeStatus(
        chat.chatId,
        threadId: threadId,
      );
    } catch (e) {
      _showSnack(describeError(e, l10n));
      return;
    }
    if (!mounted) return;
    if (!status.available) {
      _showSnack(l10n.t('e2ee_unavailable'));
      return;
    }
    final ctrl = TextEditingController();
    final pass = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('e2ee_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t(status.isDm ? 'e2ee_dm_info' : 'e2ee_room_info'),
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: l10n.t('e2ee_passphrase_hint'),
              ),
              autofocus: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('cancel')),
          ),
          if (status.enabled)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('__disable__'),
              child: Text(l10n.t('e2ee_turn_off')),
            ),
          if (status.isDm && !status.enabled)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('__native__'),
              child: Text(l10n.t('e2ee_turn_on')),
            ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: Text(l10n.t('e2ee_unlock')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (pass == null || pass.isEmpty) return;
    try {
      if (pass == '__disable__') {
        await widget.api.disableE2ee(chat.chatId, threadId: threadId);
        await widget.e2ee.clearChatKey(chat.key);
      } else if (pass == '__native__') {
        await widget.api.enableE2ee(chat.chatId, threadId: threadId);
      } else {
        await widget.api.setE2eePassphrase(
          chat.chatId,
          pass,
          enable: true,
          currentlyEnabled: status.enabled,
          isDm: status.isDm,
          threadId: threadId,
        );
      }
      if (mounted) await _selectChat(chat, topicId: _activeTopicId);
    } catch (e) {
      _showSnack(describeError(e, l10n));
    }
  }

  Future<void> _handleCallAction(
    ChatDialog chat,
    String action, {
    bool? muted,
  }) async {
    try {
      final nextCall = await widget.api.callAction(
        chat.chatId,
        action,
        muted: muted,
      );
      if (!mounted) return;
      setState(() {
        _activeInfo = ChatInfoBundle(
          description: _activeInfo.description,
          membersCount: _activeInfo.membersCount,
          members: _activeInfo.members,
          topics: _activeInfo.topics,
          call: nextCall,
        );
      });
    } on ChatApiException catch (e) {
      _showSnack(
        e.isNotSupported
            ? widget.l10n.t('call_not_supported')
            : describeError(e, widget.l10n),
      );
    } catch (e) {
      _showSnack(describeError(e, widget.l10n));
    }
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ChatSettingsSheet(
        l10n: widget.l10n,
        session: widget.session,
        themeMode: widget.themeMode,
        languageOverride: widget.languageOverride,
        onThemeModeChanged: widget.onThemeModeChanged,
        onLanguageChanged: widget.onLanguageChanged,
        onLogoutTelegram: () async {
          await widget.auth.clearLocal();
          widget.onSessionChanged(
            widget.session.copyWith(tgAuthorized: false, clearTgUser: true),
          );
        },
        onLogoutSso: () async {
          await widget.auth.logoutSso();
          widget.onSessionChanged(null);
        },
      ),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _openRoomInfoModal(ChatDialog chat) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.9,
        child: _buildRoomInfoPanel(
          chat,
          onClose: () => Navigator.of(ctx).pop(),
        ),
      ),
    );
  }

  Widget _buildRoomInfoPanel(ChatDialog chat, {VoidCallback? onClose}) {
    return RoomInfoPanel(
      chat: chat,
      messages: _messages,
      info: _activeInfo,
      loadingInfo: _loadingInfo,
      e2ee: widget.e2ee,
      encryption: _activeE2ee,
      authHeaders: widget.auth.authHeaders(),
      l10n: widget.l10n,
      activeTopicId: _activeTopicId,
      onClose: onClose,
      onTogglePin: () => _togglePin(chat),
      onToggleArchive: () => _toggleArchive(chat),
      onRename: () => _renameChatDialog(chat),
      onMarkRead: () => widget.api.markRead(
        chat.chatId,
        threadId: chat.threadId,
        waJid: chat.waJid,
      ),
      onConfigureE2ee: () => _configureE2ee(chat),
      onLockE2ee: () {
        widget.e2ee.lockChatInMemory(chat.key);
        setState(() {});
      },
      onClearE2ee: () async {
        await widget.e2ee.clearChatKey(chat.key);
        if (mounted) setState(() {});
      },
      onCallAction: (action, {muted}) =>
          _handleCallAction(chat, action, muted: muted),
      onSelectTopic: (topicId) => _selectChat(chat, topicId: topicId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isTablet = width >= 600;
    final isWideTablet = width >= 1200;

    if (!isTablet) {
      // Phone: single-pane navigation
      if (_activeChat != null) {
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) {
              setState(() {
                _activeChat = null;
                _infoOpen = false;
              });
            }
          },
          child: Scaffold(
            body: SafeArea(
              child: _buildConversationPane(
                _activeChat!,
                showBackButton: true,
                isWideTablet: false,
              ),
            ),
          ),
        );
      }
      return Scaffold(body: SafeArea(child: _buildSidebar(isTablet: false)));
    }

    // Tablet / Desktop: persistent chat list sidebar + active conversation + optional collapsible right drawer
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            SizedBox(
              width: isWideTablet ? 340 : 300,
              child: _buildSidebar(isTablet: true),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: _activeChat == null
                  ? _buildEmptySelection(context)
                  : _buildConversationPane(
                      _activeChat!,
                      showBackButton: false,
                      isWideTablet: isWideTablet,
                    ),
            ),
            if (isWideTablet && _infoOpen && _activeChat != null) ...[
              const VerticalDivider(width: 1),
              SizedBox(
                width: 320,
                child: _buildRoomInfoPanel(
                  _activeChat!,
                  onClose: () => setState(() => _infoOpen = false),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptySelection(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = widget.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.forum_outlined, size: 52, color: theme.hintColor),
            const SizedBox(height: 14),
            Text(
              l10n.t('select_conversation'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.t('select_conversation_hint'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConversationPane(
    ChatDialog chat, {
    required bool showBackButton,
    required bool isWideTablet,
  }) {
    final typing = _typingByChat[chat.key] ?? _typingByChat['${chat.chatId}:0'];
    return ConversationPane(
      chat: chat,
      api: widget.api,
      key: ValueKey('${chat.key}:$_activeTopicId'),
      e2ee: widget.e2ee,
      l10n: widget.l10n,
      messages: _messages,
      hasMore: _hasMore,
      loadingMessages: _loadingMessages,
      encryption: _activeE2ee,
      messageError: _messagesError,
      onRetry: () => _selectChat(chat, topicId: _activeTopicId),
      info: _activeInfo,
      availableReactions: _availableReactions,
      typingSender: typing,
      showBackButton: showBackButton,
      infoOpen: _infoOpen,
      activeTopicId: _activeTopicId,
      onBack: () => setState(() {
        _activeChat = null;
        _infoOpen = false;
      }),
      onToggleInfo: () {
        if (isWideTablet) {
          setState(() => _infoOpen = !_infoOpen);
        } else {
          _openRoomInfoModal(chat);
        }
      },
      onLoadOlder: _loadOlderMessages,
      onMessageSent: (msg) {
        if (_activeChat?.key != chat.key) return;
        if (!_messages.any((m) => m.id == msg.id)) {
          setState(() => _messages = [..._messages, msg]);
        }
        _updateChatByKey(
          chat.key,
          (c) => c.copyWith(
            lastMessage: msg.displayText.isNotEmpty
                ? msg.displayText
                : widget.l10n.mediaLabel(msg.mediaType),
            date: msg.date,
            topMessageId: msg.id,
          ),
        );
      },
      onMessageEdited: (msg) {
        setState(() {
          _messages = [for (final m in _messages) m.id == msg.id ? msg : m];
        });
      },
      onMessagesDeleted: (ids) {
        final set = ids.toSet();
        setState(
          () =>
              _messages = _messages.where((m) => !set.contains(m.id)).toList(),
        );
      },
      onReactionsUpdated: (msgId, reactions) {
        setState(() {
          _messages = [
            for (final m in _messages)
              m.id == msgId ? m.copyWith(reactions: reactions) : m,
          ];
        });
      },
      onConfigureE2ee: () => _configureE2ee(chat),
      onSelectTopic: (topicId) => _selectChat(chat, topicId: topicId),
      onCallAction: (action, {muted}) =>
          _handleCallAction(chat, action, muted: muted),
    );
  }

  Widget _buildSidebar({required bool isTablet}) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);
    final items = _filteredChats;

    final filters = [
      (ChatFilter.all, l10n.t('filter_all')),
      (ChatFilter.dm, l10n.t('filter_dm')),
      (ChatFilter.group, l10n.t('filter_group')),
      (ChatFilter.wa, l10n.t('filter_wa')),
      (ChatFilter.channel, l10n.t('filter_channel')),
      (ChatFilter.archived, l10n.t('filter_archived')),
    ];

    return Column(
      children: [
        // Top header
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
          child: Row(
            children: [
              Icon(
                Icons.forum_rounded,
                color: theme.colorScheme.primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.t('app_title'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: l10n.t('refresh'),
                icon: const Icon(Icons.refresh),
                onPressed: _refreshChats,
              ),
              IconButton(
                tooltip: l10n.t('settings'),
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openSettings,
              ),
            ],
          ),
        ),
        if (_wsState == WsConnectionState.reconnecting)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            color: NoemtChatTheme.e2eeGold.withValues(alpha: 0.2),
            child: Text(
              l10n.t('reconnecting'),
              style: theme.textTheme.labelSmall,
              textAlign: TextAlign.center,
            ),
          ),
        // Search box
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              isDense: true,
              hintText: l10n.t('search_chats'),
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 16),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        // Filter chips
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: filters.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, i) {
              final (filter, label) = filters[i];
              return ChoiceChip(
                label: Text(label),
                visualDensity: VisualDensity.compact,
                selected: _filter == filter,
                onSelected: (_) {
                  final switchedArchive =
                      (_filter == ChatFilter.archived) !=
                      (filter == ChatFilter.archived);
                  setState(() => _filter = filter);
                  if (switchedArchive) _refreshChats();
                },
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        const Divider(height: 1),
        if (_chatsError != null)
          ListTile(
            title: Text(_chatsError!),
            trailing: TextButton(
              onPressed: _refreshChats,
              child: Text(l10n.t('retry')),
            ),
          ),
        // Chat list
        Expanded(
          child: _loadingChats && items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
              ? Center(
                  child: Text(
                    l10n.t('no_chats'),
                    style: theme.textTheme.bodySmall,
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _refreshChats,
                  child: ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 70),
                    itemBuilder: (_, i) => _buildChatTile(items[i], isTablet),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildChatTile(ChatDialog chat, bool isTablet) {
    final theme = Theme.of(context);
    final l10n = widget.l10n;
    final selected = isTablet && _activeChat?.key == chat.key;
    final typing = _typingByChat[chat.key];
    final hasUnread = chat.unreadCount > 0 || chat.unreadMark;
    final isLockedPreview = ChatE2eeService.isEncryptedText(chat.lastMessage);

    return ListTile(
      selected: selected,
      selectedTileColor: theme.colorScheme.primary.withValues(alpha: 0.12),
      leading: ChatAvatar(
        title: chat.title,
        seed: chat.key,
        imageUrl: chat.avatarUrl(),
        headers: widget.auth.authHeaders(),
        radius: 22,
        kind: chat.kind,
        showBadge: true,
      ),
      title: Row(
        children: [
          if (chat.pinned)
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Icon(Icons.push_pin, size: 13),
            ),
          if (widget.e2ee.isUnlocked(chat.key))
            const Padding(
              padding: EdgeInsets.only(right: 4),
              child: Icon(
                Icons.lock_open,
                size: 13,
                color: NoemtChatTheme.e2eeUnlocked,
              ),
            ),
          Expanded(
            child: Text(
              chat.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
          if (chat.date > 0)
            Text(_shortDate(chat.date), style: theme.textTheme.labelSmall),
        ],
      ),
      subtitle: Row(
        children: [
          Expanded(
            child: Text(
              typing != null
                  ? '$typing ${l10n.t('is_typing')}'
                  : (isLockedPreview
                        ? '🔒 ${l10n.t('e2ee_locked')}'
                        : chat.lastMessage),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: typing != null
                  ? TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w500,
                    )
                  : null,
            ),
          ),
          if (chat.hasActiveCall)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(
                Icons.spatial_audio_off,
                size: 14,
                color: NoemtChatTheme.e2eeUnlocked,
              ),
            ),
          if (chat.unreadCount > 0)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Badge(label: Text('${chat.unreadCount}')),
            )
          else if (chat.unreadMark)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
      onTap: () => _selectChat(chat),
      onLongPress: () => _showChatMenu(chat),
    );
  }

  void _showChatMenu(ChatDialog chat) {
    final l10n = widget.l10n;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                chat.pinned ? Icons.push_pin : Icons.push_pin_outlined,
              ),
              title: Text(chat.pinned ? l10n.t('unpin') : l10n.t('pin')),
              onTap: () {
                Navigator.of(ctx).pop();
                _togglePin(chat);
              },
            ),
            ListTile(
              leading: Icon(
                chat.archived ? Icons.unarchive : Icons.archive_outlined,
              ),
              title: Text(
                chat.archived ? l10n.t('unarchive') : l10n.t('archive'),
              ),
              onTap: () {
                Navigator.of(ctx).pop();
                _toggleArchive(chat);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l10n.t('rename')),
              onTap: () {
                Navigator.of(ctx).pop();
                _renameChatDialog(chat);
              },
            ),
            ListTile(
              leading: const Icon(Icons.done_all),
              title: Text(l10n.t('mark_read')),
              onTap: () {
                Navigator.of(ctx).pop();
                widget.api
                    .markRead(
                      chat.chatId,
                      threadId: chat.threadId,
                      waJid: chat.waJid,
                    )
                    .then(
                      (_) => _updateChatByKey(
                        chat.key,
                        (c) => c.copyWith(unreadCount: 0, unreadMark: false),
                      ),
                    )
                    .catchError((_) {});
              },
            ),
          ],
        ),
      ),
    );
  }

  String _shortDate(int epochSec) {
    final dt = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.';
  }
}
