import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/chat_auth.dart';
import '../models/chat_models.dart';

class UnauthorizedException implements Exception {
  const UnauthorizedException([this.message = 'Unauthorized']);
  final String message;

  @override
  String toString() => message;
}

class ChatApiException implements Exception {
  const ChatApiException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  bool get isNotSupported => statusCode == 404 || statusCode == 501;

  @override
  String toString() => message;
}

class ChatApi {
  ChatApi({
    required this.auth,
    http.Client? httpClient,
    this.origin = kChatOrigin,
  }) : _http = httpClient ?? http.Client();

  final ChatAuthClient auth;
  final http.Client _http;
  final String origin;

  Future<Map<String, dynamic>> _getJson(String path) async {
    final r = await _http.get(
      Uri.parse('$origin$path'),
      headers: auth.authHeaders({'Accept': 'application/json'}),
    );
    return _decodeJsonResponse(r);
  }

  Future<Map<String, dynamic>> _postJson(String path, Map<String, dynamic> body) async {
    final r = await _http.post(
      Uri.parse('$origin$path'),
      headers: auth.authHeaders({
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      }),
      body: jsonEncode(body),
    );
    return _decodeJsonResponse(r);
  }

  Map<String, dynamic> _decodeJsonResponse(http.Response r) {
    if (r.statusCode == 401) {
      throw const UnauthorizedException();
    }
    Map<String, dynamic> data = {};
    if (r.bodyBytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(r.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        }
      } catch (_) {}
    }
    if (r.statusCode >= 400) {
      throw ChatApiException(
        r.statusCode,
        (data['error'] ?? 'Request failed (${r.statusCode})').toString(),
      );
    }
    return data;
  }

  Future<String?> fetchLanguage() async {
    try {
      final data = await _getJson('/api/language');
      final lang = data['language']?.toString();
      return (lang == 'en' || lang == 'de') ? lang : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<ChatDialog>> fetchChats({bool archived = false}) async {
    final data = await _getJson(archived ? '/api/chats?archived=1' : '/api/chats');
    final raw = data['chats'] as List? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(ChatDialog.fromJson)
        .toList();
  }

  Future<({List<ChatMessage> messages, bool hasMore})> fetchMessages(
    String chatId, {
    int threadId = 0,
    int offsetId = 0,
    int limit = 50,
  }) async {
    final params = <String, String>{
      'limit': '$limit',
      if (threadId > 0) 'threadId': '$threadId',
      if (offsetId > 0) 'offsetId': '$offsetId',
    };
    final qs = Uri(queryParameters: params).query;
    final data = await _getJson('/api/chats/${Uri.encodeComponent(chatId)}/messages?$qs');
    final msgs = (data['messages'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList();
    return (messages: msgs, hasMore: data['hasMore'] == true);
  }

  Future<List<ChatMessage>> searchMessages(
    String chatId,
    String query, {
    int threadId = 0,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final params = <String, String>{
      'q': q,
      if (threadId > 0) 'threadId': '$threadId',
    };
    final qs = Uri(queryParameters: params).query;
    final data = await _getJson('/api/chats/${Uri.encodeComponent(chatId)}/search?$qs');
    return (data['messages'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList();
  }

  Future<ChatMessage?> sendMessage(
    String chatId, {
    String text = '',
    int threadId = 0,
    int replyTo = 0,
    String? fileBase64,
    String? fileName,
  }) async {
    final data = await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/send', {
      'text': text,
      if (threadId > 0) 'threadId': threadId,
      if (replyTo > 0) 'replyTo': replyTo,
      if (fileBase64 != null && fileBase64.isNotEmpty) 'fileBase64': fileBase64,
      if (fileName != null && fileName.isNotEmpty) 'fileName': fileName,
    });
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<ChatMessage?> sendVoiceMessage(
    String chatId, {
    required String fileBase64,
    int duration = 1,
    int threadId = 0,
    int replyTo = 0,
  }) async {
    final data = await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/voice', {
      'fileBase64': fileBase64,
      'duration': duration,
      if (threadId > 0) 'threadId': threadId,
      if (replyTo > 0) 'replyTo': replyTo,
    });
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<ChatMessage?> editMessage(String chatId, int msgId, String text) async {
    final data = await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/edit', {
      'msgId': msgId,
      'text': text,
    });
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  Future<void> deleteMessages(String chatId, List<int> msgIds) async {
    await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/delete', {
      'msgIds': msgIds,
    });
  }

  Future<List<MessageReaction>> react(
    String chatId, {
    required int msgId,
    required String emoji,
    bool remove = false,
    int threadId = 0,
    String? waJid,
    List<MessageReaction>? chosenReactions,
  }) async {
    final data = await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/react', {
      'msgId': msgId,
      'emoji': emoji,
      'remove': remove,
      if (threadId > 0) 'threadId': threadId,
      if (waJid != null && waJid.isNotEmpty) 'waJid': waJid,
      if (chosenReactions != null)
        'chosenReactions': chosenReactions.map((r) => r.toApiJson()).toList(),
    });
    return (data['reactions'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MessageReaction.fromJson)
        .toList();
  }

  Future<void> markRead(
    String chatId, {
    int threadId = 0,
    int maxId = 0,
    String? waJid,
  }) async {
    await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/read', {
      if (threadId > 0) 'threadId': threadId,
      if (maxId > 0) 'maxId': maxId,
      if (waJid != null && waJid.isNotEmpty) 'waJid': waJid,
    });
  }

  Future<void> setPinned(String chatId, {int threadId = 0, required bool pinned}) async {
    await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/pin', {
      'threadId': threadId,
      'pinned': pinned,
    });
  }

  Future<void> reorderPins(List<String> keys) async {
    await _postJson('/api/chats/pins/reorder', {'order': keys});
  }

  Future<void> setArchived(String chatId, {int threadId = 0, required bool archived}) async {
    await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/archive', {
      'threadId': threadId,
      'archived': archived,
    });
  }

  Future<void> renameChat(String chatId, {int threadId = 0, required String title}) async {
    await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/rename', {
      'threadId': threadId,
      'title': title,
    });
  }

  Future<void> sendTyping(String chatId, {int threadId = 0}) async {
    try {
      await _postJson('/api/chats/${Uri.encodeComponent(chatId)}/typing', {
        if (threadId > 0) 'threadId': threadId,
      });
    } catch (_) {}
  }

  Future<List<String>> fetchAvailableReactions() async {
    try {
      final data = await _getJson('/api/reactions/available');
      final top = (data['top'] as List? ?? const []).map((e) => e.toString()).toList();
      if (top.isNotEmpty) return top;
      final avail = (data['available'] as List? ?? const []).map((e) => e.toString()).toList();
      if (avail.isNotEmpty) return avail.take(12).toList();
    } catch (_) {}
    return const ['👍', '❤', '😂', '🔥', '🎉', '😢', '🙏', '👀'];
  }

  Future<List<StickerPack>> fetchStickerPacks() async {
    try {
      final data = await _getJson('/api/stickers/packs');
      final list = (data['packs'] ?? data['telegram'] ?? const []) as List;
      return list
          .whereType<Map<String, dynamic>>()
          .map(StickerPack.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<List<StickerItem>> fetchStickerPackItems(String shortName) async {
    try {
      final data = await _getJson('/api/stickers/tg/${Uri.encodeComponent(shortName)}');
      return (data['stickers'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(StickerItem.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<ChatMessage?> sendSticker(
    String chatId,
    StickerItem sticker, {
    int threadId = 0,
    int replyTo = 0,
  }) async {
    final data = await _postJson('/api/stickers/send', {
      'chatId': chatId,
      'kind': 'tg',
      'id': sticker.id,
      'accessHash': sticker.accessHash,
      'fileReferenceB64': sticker.fileReferenceB64,
      if (threadId > 0) 'threadId': threadId,
      if (replyTo > 0) 'replyTo': replyTo,
    });
    return data['message'] is Map<String, dynamic>
        ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
        : null;
  }

  /// Fetches extended group info, members, forum topics, and active call state.
  /// Gracefully degrades when optional server routes are not present.
  Future<ChatInfoBundle> fetchChatInfo(ChatDialog chat) async {
    String description = chat.description;
    int membersCount = chat.membersCount;
    var members = <GroupMember>[];
    var topics = <ForumTopic>[];
    var call = GroupCallState(active: chat.hasActiveCall);

    final encodedId = Uri.encodeComponent(chat.chatId);

    try {
      final info = await _getJson('/api/chats/$encodedId/info');
      description = (info['description'] ?? info['about'] ?? description).toString();
      membersCount = (info['membersCount'] as num?)?.toInt() ?? membersCount;
      if (info['members'] is List) {
        members = (info['members'] as List)
            .whereType<Map<String, dynamic>>()
            .map(GroupMember.fromJson)
            .toList();
      }
      if (info['topics'] is List) {
        topics = (info['topics'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ForumTopic.fromJson)
            .toList();
      }
      if (info['call'] is Map<String, dynamic>) {
        call = GroupCallState.fromJson(info['call'] as Map<String, dynamic>);
      }
    } catch (_) {}

    if (members.isEmpty && (chat.kind == ChatKind.group || chat.kind == ChatKind.channel)) {
      try {
        final mData = await _getJson('/api/chats/$encodedId/members');
        members = (mData['members'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(GroupMember.fromJson)
            .toList();
      } catch (_) {}
    }

    if (topics.isEmpty && chat.isForum) {
      try {
        final tData = await _getJson('/api/chats/$encodedId/topics');
        topics = (tData['topics'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ForumTopic.fromJson)
            .toList();
      } catch (_) {}
    }

    try {
      final cData = await _getJson('/api/chats/$encodedId/call');
      call = cData['call'] is Map<String, dynamic>
          ? GroupCallState.fromJson(cData['call'] as Map<String, dynamic>)
          : GroupCallState.fromJson(cData);
    } catch (_) {}

    return ChatInfoBundle(
      description: description,
      membersCount: membersCount,
      members: members,
      topics: topics,
      call: call,
    );
  }

  Future<GroupCallState> callAction(
    String chatId,
    String action, {
    bool? muted,
  }) async {
    final data = await _postJson(
      '/api/chats/${Uri.encodeComponent(chatId)}/call/$action',
      {'muted': ?muted},
    );
    if (data['call'] is Map<String, dynamic>) {
      return GroupCallState.fromJson(data['call'] as Map<String, dynamic>);
    }
    return GroupCallState.fromJson(data);
  }
}
