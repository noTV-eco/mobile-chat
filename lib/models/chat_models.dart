const String kAccountOrigin = 'https://account.noemt.dev';
const String kChatOrigin = 'https://chat.noemt.dev';
const String kChatWsOrigin = 'wss://chat.noemt.dev';
const String kSsoLogoutUrl = 'https://media.noemt.dev/app/api/logout';

enum ChatKind { dm, group, channel, wa }

enum ChatFilter { all, dm, group, wa, channel, archived }

ChatKind parseChatKind(String? raw) {
  return switch (raw?.toLowerCase()) {
    'wa' || 'whatsapp' => ChatKind.wa,
    'group' || 'supergroup' || 'forum' => ChatKind.group,
    'channel' => ChatKind.channel,
    _ => ChatKind.dm,
  };
}

class TelegramUser {
  const TelegramUser({
    required this.id,
    this.firstName = '',
    this.lastName = '',
    this.username = '',
    this.phone = '',
    this.premium = false,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String username;
  final String phone;
  final bool premium;

  String get displayName {
    final full = [firstName, lastName].where((s) => s.isNotEmpty).join(' ');
    if (full.isNotEmpty) return full;
    if (username.isNotEmpty) return '@$username';
    return phone.isNotEmpty ? phone : id;
  }

  factory TelegramUser.fromJson(Map<String, dynamic> j) => TelegramUser(
        id: (j['id'] ?? '').toString(),
        firstName: (j['firstName'] ?? '').toString(),
        lastName: (j['lastName'] ?? '').toString(),
        username: (j['username'] ?? '').toString(),
        phone: (j['phone'] ?? '').toString(),
        premium: j['premium'] == true,
      );
}

class ChatSession {
  const ChatSession({
    required this.ssoAuthenticated,
    required this.tgAuthorized,
    this.tgConfigured = true,
    this.email,
    this.language,
    this.tgUser,
  });

  final bool ssoAuthenticated;
  final bool tgAuthorized;
  final bool tgConfigured;
  final String? email;
  final String? language;
  final TelegramUser? tgUser;

  ChatSession copyWith({
    bool? ssoAuthenticated,
    bool? tgAuthorized,
    bool? tgConfigured,
    String? email,
    String? language,
    TelegramUser? tgUser,
    bool clearTgUser = false,
  }) =>
      ChatSession(
        ssoAuthenticated: ssoAuthenticated ?? this.ssoAuthenticated,
        tgAuthorized: tgAuthorized ?? this.tgAuthorized,
        tgConfigured: tgConfigured ?? this.tgConfigured,
        email: email ?? this.email,
        language: language ?? this.language,
        tgUser: clearTgUser ? null : (tgUser ?? this.tgUser),
      );
}

class ChatDialog {
  const ChatDialog({
    required this.key,
    required this.chatId,
    required this.threadId,
    required this.title,
    required this.kind,
    this.originalTitle,
    this.renamed = false,
    this.waJid,
    this.hasPhoto = false,
    this.membersCount = 0,
    this.pinned = false,
    this.pinOrder,
    this.archived = false,
    this.readOnly = false,
    this.lastMessage = '',
    this.date = 0,
    this.topMessageId = 0,
    this.unreadMark = false,
    this.unreadCount = 0,
    this.readOutboxMaxId = 0,
    this.isForum = false,
    this.hasActiveCall = false,
    this.description = '',
  });

  final String key;
  final String chatId;
  final int threadId;
  final String title;
  final String? originalTitle;
  final bool renamed;
  final ChatKind kind;
  final String? waJid;
  final bool hasPhoto;
  final int membersCount;
  final bool pinned;
  final int? pinOrder;
  final bool archived;
  final bool readOnly;
  final String lastMessage;
  final int date;
  final int topMessageId;
  final bool unreadMark;
  final int unreadCount;
  final int readOutboxMaxId;
  final bool isForum;
  final bool hasActiveCall;
  final String description;

  String? avatarUrl({String origin = kChatOrigin}) {
    if (!hasPhoto && kind != ChatKind.wa) return null;
    if (kind == ChatKind.wa && waJid != null && waJid!.isNotEmpty) {
      return '$origin/api/avatar/wa/${Uri.encodeComponent(waJid!)}';
    }
    return '$origin/api/avatar/${Uri.encodeComponent(chatId)}';
  }

  ChatDialog copyWith({
    String? title,
    String? originalTitle,
    bool? renamed,
    int? membersCount,
    bool? pinned,
    int? pinOrder,
    bool clearPinOrder = false,
    bool? archived,
    String? lastMessage,
    int? date,
    int? topMessageId,
    bool? unreadMark,
    int? unreadCount,
    int? readOutboxMaxId,
    bool? isForum,
    bool? hasActiveCall,
    String? description,
  }) =>
      ChatDialog(
        key: key,
        chatId: chatId,
        threadId: threadId,
        title: title ?? this.title,
        originalTitle: originalTitle ?? this.originalTitle,
        renamed: renamed ?? this.renamed,
        kind: kind,
        waJid: waJid,
        hasPhoto: hasPhoto,
        membersCount: membersCount ?? this.membersCount,
        pinned: pinned ?? this.pinned,
        pinOrder: clearPinOrder ? null : (pinOrder ?? this.pinOrder),
        archived: archived ?? this.archived,
        readOnly: readOnly,
        lastMessage: lastMessage ?? this.lastMessage,
        date: date ?? this.date,
        topMessageId: topMessageId ?? this.topMessageId,
        unreadMark: unreadMark ?? this.unreadMark,
        unreadCount: unreadCount ?? this.unreadCount,
        readOutboxMaxId: readOutboxMaxId ?? this.readOutboxMaxId,
        isForum: isForum ?? this.isForum,
        hasActiveCall: hasActiveCall ?? this.hasActiveCall,
        description: description ?? this.description,
      );

  factory ChatDialog.fromJson(Map<String, dynamic> j) {
    final chatId = (j['chatId'] ?? '').toString();
    final threadId = (j['threadId'] as num?)?.toInt() ?? 0;
    return ChatDialog(
      key: (j['key'] ?? '$chatId:$threadId').toString(),
      chatId: chatId,
      threadId: threadId,
      title: (j['title'] ?? chatId).toString(),
      originalTitle: j['originalTitle']?.toString(),
      renamed: j['renamed'] == true,
      kind: parseChatKind(j['kind']?.toString()),
      waJid: j['waJid']?.toString(),
      hasPhoto: j['hasPhoto'] == true,
      membersCount: (j['membersCount'] as num?)?.toInt() ?? 0,
      pinned: j['pinned'] == true,
      pinOrder: (j['pinOrder'] as num?)?.toInt(),
      archived: j['archived'] == true,
      readOnly: j['readOnly'] == true,
      lastMessage: (j['lastMessage'] ?? '').toString(),
      date: (j['date'] as num?)?.toInt() ?? 0,
      topMessageId: (j['topMessageId'] as num?)?.toInt() ?? 0,
      unreadMark: j['unreadMark'] == true,
      unreadCount: (j['unreadCount'] as num?)?.toInt() ?? 0,
      readOutboxMaxId: (j['readOutboxMaxId'] as num?)?.toInt() ?? 0,
      isForum: j['isForum'] == true || j['forum'] == true,
      hasActiveCall: j['hasActiveCall'] == true || j['activeCall'] == true,
      description: (j['description'] ?? '').toString(),
    );
  }
}

class MessageReaction {
  const MessageReaction({
    required this.kind,
    this.emoji = '',
    this.documentId = '',
    required this.count,
    this.chosen = false,
  });

  final String kind;
  final String emoji;
  final String documentId;
  final int count;
  final bool chosen;

  String get displayLabel => emoji.isNotEmpty ? emoji : '✨';

  Map<String, dynamic> toApiJson() => kind == 'custom'
      ? {'kind': 'custom', 'documentId': documentId}
      : {'kind': 'emoji', 'emoji': emoji};

  factory MessageReaction.fromJson(Map<String, dynamic> j) => MessageReaction(
        kind: (j['kind'] ?? 'emoji').toString(),
        emoji: (j['emoji'] ?? '').toString(),
        documentId: (j['documentId'] ?? '').toString(),
        count: (j['count'] as num?)?.toInt() ?? 1,
        chosen: j['chosen'] == true,
      );
}

class MessageEntity {
  const MessageEntity({
    required this.type,
    required this.offset,
    required this.length,
    this.url = '',
    this.language = '',
    this.documentId = '',
  });

  final String type;
  final int offset;
  final int length;
  final String url;
  final String language;
  final String documentId;

  factory MessageEntity.fromJson(Map<String, dynamic> j) => MessageEntity(
        type: (j['type'] ?? '').toString(),
        offset: (j['offset'] as num?)?.toInt() ?? 0,
        length: (j['length'] as num?)?.toInt() ?? 0,
        url: (j['url'] ?? '').toString(),
        language: (j['language'] ?? '').toString(),
        documentId: (j['documentId'] ?? '').toString(),
      );
}

class ReplyPreview {
  const ReplyPreview({required this.id, required this.senderName, required this.text});

  final int id;
  final String senderName;
  final String text;

  factory ReplyPreview.fromJson(Map<String, dynamic> j) => ReplyPreview(
        id: (j['id'] as num?)?.toInt() ?? 0,
        senderName: (j['senderName'] ?? '').toString(),
        text: (j['text'] ?? '').toString(),
      );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    this.text = '',
    this.displayText = '',
    this.date = 0,
    this.edited = false,
    this.out = false,
    this.senderId = '',
    this.senderName = '',
    this.senderColor,
    this.isService = false,
    this.serviceAction = '',
    this.hasPhoto = false,
    this.hasMedia = false,
    this.mediaType = '',
    this.mimeType = '',
    this.fileName = '',
    this.mediaWidth = 0,
    this.mediaHeight = 0,
    this.mediaDuration = 0,
    this.stickerEmoji = '',
    this.entities = const [],
    this.reactions = const [],
    this.replyTo = 0,
    this.replyPreview,
    this.threadId = 0,
    this.canEdit = false,
    this.canDelete = true,
  });

  final int id;
  final String text;
  final String displayText;
  final int date;
  final bool edited;
  final bool out;
  final String senderId;
  final String senderName;
  final String? senderColor;
  final bool isService;
  final String serviceAction;
  final bool hasPhoto;
  final bool hasMedia;
  final String mediaType;
  final String mimeType;
  final String fileName;
  final int mediaWidth;
  final int mediaHeight;
  final double mediaDuration;
  final String stickerEmoji;
  final List<MessageEntity> entities;
  final List<MessageReaction> reactions;
  final int replyTo;
  final ReplyPreview? replyPreview;
  final int threadId;
  final bool canEdit;
  final bool canDelete;

  String mediaUrl(String chatId, {bool thumb = false, String origin = kChatOrigin}) =>
      '$origin/api/media/${Uri.encodeComponent(chatId)}/$id${thumb ? '?thumb=1' : ''}';

  ChatMessage copyWith({
    String? text,
    String? displayText,
    bool? edited,
    List<MessageReaction>? reactions,
    ReplyPreview? replyPreview,
  }) =>
      ChatMessage(
        id: id,
        text: text ?? this.text,
        displayText: displayText ?? this.displayText,
        date: date,
        edited: edited ?? this.edited,
        out: out,
        senderId: senderId,
        senderName: senderName,
        senderColor: senderColor,
        isService: isService,
        serviceAction: serviceAction,
        hasPhoto: hasPhoto,
        hasMedia: hasMedia,
        mediaType: mediaType,
        mimeType: mimeType,
        fileName: fileName,
        mediaWidth: mediaWidth,
        mediaHeight: mediaHeight,
        mediaDuration: mediaDuration,
        stickerEmoji: stickerEmoji,
        entities: entities,
        reactions: reactions ?? this.reactions,
        replyTo: replyTo,
        replyPreview: replyPreview ?? this.replyPreview,
        threadId: threadId,
        canEdit: canEdit,
        canDelete: canDelete,
      );

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
        id: (j['id'] as num?)?.toInt() ?? 0,
        text: (j['text'] ?? '').toString(),
        displayText: (j['displayText'] ?? j['text'] ?? '').toString(),
        date: (j['date'] as num?)?.toInt() ?? 0,
        edited: j['edited'] == true,
        out: j['out'] == true,
        senderId: (j['senderId'] ?? '').toString(),
        senderName: (j['senderName'] ?? '').toString(),
        senderColor: j['senderColor']?.toString(),
        isService: j['isService'] == true || j['service'] == true,
        serviceAction: (j['serviceAction'] ?? j['action'] ?? '').toString(),
        hasPhoto: j['hasPhoto'] == true,
        hasMedia: j['hasMedia'] == true,
        mediaType: (j['mediaType'] ?? '').toString(),
        mimeType: (j['mimeType'] ?? '').toString(),
        fileName: (j['fileName'] ?? '').toString(),
        mediaWidth: (j['mediaWidth'] as num?)?.toInt() ?? 0,
        mediaHeight: (j['mediaHeight'] as num?)?.toInt() ?? 0,
        mediaDuration: (j['mediaDuration'] as num?)?.toDouble() ?? 0,
        stickerEmoji: (j['stickerEmoji'] ?? '').toString(),
        entities: (j['entities'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(MessageEntity.fromJson)
            .toList(),
        reactions: (j['reactions'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(MessageReaction.fromJson)
            .toList(),
        replyTo: (j['replyTo'] as num?)?.toInt() ?? 0,
        replyPreview: j['replyPreview'] is Map<String, dynamic>
            ? ReplyPreview.fromJson(j['replyPreview'] as Map<String, dynamic>)
            : null,
        threadId: (j['threadId'] as num?)?.toInt() ?? 0,
        canEdit: j['canEdit'] == true,
        canDelete: j['canDelete'] != false,
      );
}

class GroupMember {
  const GroupMember({
    required this.id,
    required this.name,
    this.username = '',
    this.role = 'member',
    this.online = false,
    this.bot = false,
  });

  final String id;
  final String name;
  final String username;
  final String role;
  final bool online;
  final bool bot;

  factory GroupMember.fromJson(Map<String, dynamic> j) => GroupMember(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? j['displayName'] ?? j['firstName'] ?? '').toString(),
        username: (j['username'] ?? '').toString(),
        role: (j['role'] ?? 'member').toString(),
        online: j['online'] == true,
        bot: j['bot'] == true,
      );
}

class ForumTopic {
  const ForumTopic({
    required this.id,
    required this.title,
    this.iconEmoji = '',
    this.unreadCount = 0,
    this.lastMessage = '',
    this.date = 0,
    this.closed = false,
    this.pinned = false,
  });

  final int id;
  final String title;
  final String iconEmoji;
  final int unreadCount;
  final String lastMessage;
  final int date;
  final bool closed;
  final bool pinned;

  factory ForumTopic.fromJson(Map<String, dynamic> j) => ForumTopic(
        id: (j['id'] ?? j['threadId'] as num?)?.toInt() ?? 0,
        title: (j['title'] ?? '').toString(),
        iconEmoji: (j['iconEmoji'] ?? '').toString(),
        unreadCount: (j['unreadCount'] as num?)?.toInt() ?? 0,
        lastMessage: (j['lastMessage'] ?? '').toString(),
        date: (j['date'] as num?)?.toInt() ?? 0,
        closed: j['closed'] == true,
        pinned: j['pinned'] == true,
      );
}

class GroupCallState {
  const GroupCallState({
    this.active = false,
    this.callId = '',
    this.title = '',
    this.participantsCount = 0,
    this.joined = false,
    this.muted = true,
    this.participants = const [],
  });

  final bool active;
  final String callId;
  final String title;
  final int participantsCount;
  final bool joined;
  final bool muted;
  final List<String> participants;

  GroupCallState copyWith({
    bool? active,
    String? callId,
    String? title,
    int? participantsCount,
    bool? joined,
    bool? muted,
    List<String>? participants,
  }) =>
      GroupCallState(
        active: active ?? this.active,
        callId: callId ?? this.callId,
        title: title ?? this.title,
        participantsCount: participantsCount ?? this.participantsCount,
        joined: joined ?? this.joined,
        muted: muted ?? this.muted,
        participants: participants ?? this.participants,
      );

  factory GroupCallState.fromJson(Map<String, dynamic> j) => GroupCallState(
        active: j['active'] == true,
        callId: (j['callId'] ?? j['id'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        participantsCount: (j['participantsCount'] as num?)?.toInt() ?? 0,
        joined: j['joined'] == true,
        muted: j['muted'] != false,
        participants: (j['participants'] as List? ?? const [])
            .map((e) => e is Map ? (e['name'] ?? e['id'] ?? '').toString() : e.toString())
            .where((s) => s.isNotEmpty)
            .toList(),
      );
}

class ChatInfoBundle {
  const ChatInfoBundle({
    this.description = '',
    this.membersCount = 0,
    this.members = const [],
    this.topics = const [],
    this.call = const GroupCallState(),
  });

  final String description;
  final int membersCount;
  final List<GroupMember> members;
  final List<ForumTopic> topics;
  final GroupCallState call;
}

class StickerItem {
  const StickerItem({
    required this.id,
    required this.accessHash,
    required this.fileReferenceB64,
    this.emoji = '🙂',
    this.mimeType = 'image/webp',
    this.url = '',
  });

  final String id;
  final String accessHash;
  final String fileReferenceB64;
  final String emoji;
  final String mimeType;
  final String url;

  factory StickerItem.fromJson(Map<String, dynamic> j) => StickerItem(
        id: (j['id'] ?? '').toString(),
        accessHash: (j['accessHash'] ?? '').toString(),
        fileReferenceB64: (j['fileReferenceB64'] ?? '').toString(),
        emoji: (j['emoji'] ?? '🙂').toString(),
        mimeType: (j['mimeType'] ?? 'image/webp').toString(),
        url: (j['url'] ?? '').toString(),
      );
}

class StickerPack {
  const StickerPack({
    required this.shortName,
    required this.title,
    this.count = 0,
    this.stickers = const [],
  });

  final String shortName;
  final String title;
  final int count;
  final List<StickerItem> stickers;

  factory StickerPack.fromJson(Map<String, dynamic> j) => StickerPack(
        shortName: (j['shortName'] ?? j['id'] ?? '').toString(),
        title: (j['title'] ?? j['shortName'] ?? '').toString(),
        count: (j['count'] as num?)?.toInt() ?? 0,
        stickers: (j['stickers'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(StickerItem.fromJson)
            .toList(),
      );
}

sealed class ChatWsEvent {
  const ChatWsEvent();

  static ChatWsEvent? tryParse(Map<String, dynamic> j) {
    final type = (j['type'] ?? '').toString();
    switch (type) {
      case 'new_message':
        if (j['message'] is! Map<String, dynamic>) return null;
        return WsNewMessage(
          chatId: (j['chatId'] ?? '').toString(),
          threadId: (j['threadId'] as num?)?.toInt() ?? 0,
          message: ChatMessage.fromJson(j['message'] as Map<String, dynamic>),
        );
      case 'edit_message':
        if (j['message'] is! Map<String, dynamic>) return null;
        return WsEditMessage(
          chatId: (j['chatId'] ?? '').toString(),
          threadId: (j['threadId'] as num?)?.toInt() ?? 0,
          message: ChatMessage.fromJson(j['message'] as Map<String, dynamic>),
        );
      case 'delete_messages':
        return WsDeleteMessages(
          chatId: (j['chatId'] ?? '').toString(),
          msgIds: (j['msgIds'] as List? ?? const []).map((e) => (e as num).toInt()).toList(),
        );
      case 'typing':
        return WsTyping(
          chatId: (j['chatId'] ?? '').toString(),
          threadId: (j['threadId'] as num?)?.toInt() ?? 0,
          senderName: (j['senderName'] ?? '').toString(),
        );
      case 'reactions':
        return WsReactions(
          chatId: (j['chatId'] ?? '').toString(),
          msgId: (j['msgId'] as num?)?.toInt() ?? 0,
          threadId: (j['threadId'] as num?)?.toInt() ?? 0,
          reactions: (j['reactions'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(MessageReaction.fromJson)
              .toList(),
        );
      case 'read_outbox':
        return WsReadOutbox(
          chatId: (j['chatId'] ?? '').toString(),
          threadId: (j['threadId'] as num?)?.toInt() ?? 0,
          maxId: (j['maxId'] as num?)?.toInt() ?? 0,
        );
      case 'read_inbox':
        return WsReadInbox(
          chatId: (j['chatId'] ?? '').toString(),
          threadId: (j['threadId'] as num?)?.toInt() ?? 0,
          maxId: (j['maxId'] as num?)?.toInt() ?? 0,
          unreadCount: (j['unreadCount'] as num?)?.toInt() ?? 0,
        );
      case 'unread_mark':
        return WsUnreadMark(
          chatId: (j['chatId'] ?? '').toString(),
          threadId: (j['threadId'] as num?)?.toInt() ?? 0,
          unread: j['unread'] == true,
        );
      case 'pins_reordered':
        return WsPinsReordered(
          order: (j['order'] as List? ?? const []).map((e) => e.toString()).toList(),
        );
      case 'group_call':
      case 'call_update':
        return WsCallUpdate(
          chatId: (j['chatId'] ?? '').toString(),
          call: j['call'] is Map<String, dynamic>
              ? GroupCallState.fromJson(j['call'] as Map<String, dynamic>)
              : GroupCallState.fromJson(j),
        );
      default:
        return null;
    }
  }
}

class WsNewMessage extends ChatWsEvent {
  const WsNewMessage({required this.chatId, required this.threadId, required this.message});
  final String chatId;
  final int threadId;
  final ChatMessage message;
}

class WsEditMessage extends ChatWsEvent {
  const WsEditMessage({required this.chatId, required this.threadId, required this.message});
  final String chatId;
  final int threadId;
  final ChatMessage message;
}

class WsDeleteMessages extends ChatWsEvent {
  const WsDeleteMessages({required this.chatId, required this.msgIds});
  final String chatId;
  final List<int> msgIds;
}

class WsTyping extends ChatWsEvent {
  const WsTyping({required this.chatId, required this.threadId, required this.senderName});
  final String chatId;
  final int threadId;
  final String senderName;
}

class WsReactions extends ChatWsEvent {
  const WsReactions({
    required this.chatId,
    required this.msgId,
    required this.threadId,
    required this.reactions,
  });
  final String chatId;
  final int msgId;
  final int threadId;
  final List<MessageReaction> reactions;
}

class WsReadOutbox extends ChatWsEvent {
  const WsReadOutbox({required this.chatId, required this.threadId, required this.maxId});
  final String chatId;
  final int threadId;
  final int maxId;
}

class WsReadInbox extends ChatWsEvent {
  const WsReadInbox({
    required this.chatId,
    required this.threadId,
    required this.maxId,
    required this.unreadCount,
  });
  final String chatId;
  final int threadId;
  final int maxId;
  final int unreadCount;
}

class WsUnreadMark extends ChatWsEvent {
  const WsUnreadMark({required this.chatId, required this.threadId, required this.unread});
  final String chatId;
  final int threadId;
  final bool unread;
}

class WsPinsReordered extends ChatWsEvent {
  const WsPinsReordered({required this.order});
  final List<String> order;
}

class WsCallUpdate extends ChatWsEvent {
  const WsCallUpdate({required this.chatId, required this.call});
  final String chatId;
  final GroupCallState call;
}
