import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/chat_auth.dart';
import '../models/chat_models.dart';

/// The noemt SSO session is missing, expired or not allowed to use chat (HTTP 401 with a
/// `loginUrl`, or 403 "Forbidden" from `chat/src/access.js`). The app must sign in again.
class UnauthorizedException implements Exception {
  const UnauthorizedException({this.accessDenied = false});
  final bool accessDenied;

  @override
  String toString() => accessDenied ? 'Forbidden' : 'Unauthorized';
}

/// SSO is fine, but the chat server's Telegram session is not signed in (HTTP 401 without
/// `loginUrl`, usually `needsTgAuth`). The app shows the Telegram sign-in step.
class TelegramUnauthorizedException implements Exception {
  const TelegramUnauthorizedException();

  @override
  String toString() => 'Telegram session not authorized';
}

class ChatApiException implements Exception {
  const ChatApiException(this.statusCode, this.message, {this.code = ''});
  final int statusCode;

  /// Server text (English); empty when the server sent none.
  final String message;

  /// Machine-readable code from the server (`e2ee_no_files`, `no_key`, `webrtc_required`, …)
  /// or a client code (`too_large`).
  final String code;

  bool get isNotSupported => statusCode == 404 || statusCode == 501;

  @override
  String toString() =>
      message.isNotEmpty ? message : 'Request failed ($statusCode)';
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

  static const _timeout = Duration(seconds: 45);

  String _chat(String chatId) => '/api/chats/${Uri.encodeComponent(chatId)}';

  Future<http.Response> _guard(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(_timeout);
    } on Exception catch (e) {
      throw ChatNetworkException(e);
    }
  }

  Future<Map<String, dynamic>> _getJson(String path) async {
    final r = await _guard(
      () => _http.get(
        Uri.parse('$origin$path'),
        headers: auth.authHeaders({'Accept': 'application/json'}),
      ),
    );
    return decodeResponse(r);
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final r = await _guard(
      () => _http.post(
        Uri.parse('$origin$path'),
        headers: auth.authHeaders({
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        }),
        body: jsonEncode(body),
      ),
    );
    return decodeResponse(r);
  }

  /// Maps a chat server response to data or a typed exception.
  static Map<String, dynamic> decodeResponse(http.Response r) {
    Map<String, dynamic> data = {};
    if (r.bodyBytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(r.bodyBytes));
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {}
    }
    final error = (data['error'] ?? '').toString();
    if (r.statusCode == 401) {
      final ssoMissing =
          data.containsKey('loginUrl') || error == 'Authentication required';
      if (ssoMissing) throw const UnauthorizedException();
      if (data['needsPassword'] != true) {
        throw const TelegramUnauthorizedException();
      }
    }
    if (r.statusCode == 403 && error == 'Forbidden') {
      throw const UnauthorizedException(accessDenied: true);
    }
    if (r.statusCode == 413) {
      throw ChatApiException(413, error, code: 'too_large');
    }
    if (r.statusCode >= 400) {
      throw ChatApiException(
        r.statusCode,
        error,
        code: (data['code'] ?? '').toString(),
      );
    }
    return data;
  }

  ChatMessage? _messageOf(Map<String, dynamic> data) =>
      data['message'] is Map<String, dynamic>
      ? ChatMessage.fromJson(data['message'] as Map<String, dynamic>)
      : null;

  Future<String?> fetchLanguage() async {
    try {
      final data = await _getJson('/api/language');
      final lang = data['language']?.toString();
      return (lang == 'ru' || lang == 'en' || lang == 'de') ? lang : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<ChatDialog>> fetchChats({bool archived = false}) async {
    final data = await _getJson(
      archived ? '/api/chats?archived=1' : '/api/chats',
    );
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
    final data = await _getJson('${_chat(chatId)}/messages?$qs');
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
    final data = await _getJson('${_chat(chatId)}/search?$qs');
    return (data['messages'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson)
        .toList();
  }

  /// [e2ee] tells the server whether the user expects this message to be encrypted. The server
  /// refuses (409 `e2ee_state_mismatch`) when its state differs, so text the user believes is
  /// encrypted is never sent in plain text.
  Future<ChatMessage?> sendMessage(
    String chatId, {
    String text = '',
    int threadId = 0,
    int replyTo = 0,
    String? fileBase64,
    String? fileName,
    bool? e2ee,
  }) async {
    final data = await _postJson('${_chat(chatId)}/send', {
      'text': text,
      if (threadId > 0) 'threadId': threadId,
      if (replyTo > 0) 'replyTo': replyTo,
      if (fileBase64 != null && fileBase64.isNotEmpty) 'fileBase64': fileBase64,
      if (fileName != null && fileName.isNotEmpty) 'fileName': fileName,
      'e2ee': ?e2ee,
    });
    return _messageOf(data);
  }

  Future<ChatMessage?> sendVoiceMessage(
    String chatId, {
    required String fileBase64,
    int duration = 1,
    int threadId = 0,
    int replyTo = 0,
  }) async {
    final data = await _postJson('${_chat(chatId)}/voice', {
      'fileBase64': fileBase64,
      'duration': duration < 1 ? 1 : duration,
      if (threadId > 0) 'threadId': threadId,
      if (replyTo > 0) 'replyTo': replyTo,
    });
    return _messageOf(data);
  }

  /// An encrypted message stays encrypted when edited: pass [e2ee] = true for those.
  Future<ChatMessage?> editMessage(
    String chatId,
    int msgId,
    String text, {
    int threadId = 0,
    bool e2ee = false,
  }) async {
    final data = await _postJson('${_chat(chatId)}/edit', {
      'msgId': msgId,
      'text': text,
      if (threadId > 0) 'threadId': threadId,
      if (e2ee) 'e2ee': true,
    });
    return _messageOf(data);
  }

  Future<void> deleteMessages(String chatId, List<int> msgIds) async {
    await _postJson('${_chat(chatId)}/delete', {'msgIds': msgIds});
  }

  /// Sets the full list of the user's reactions on a message ([chosenReactions]); [emoji] is
  /// still sent so the WhatsApp bridge can mirror it.
  Future<List<MessageReaction>> react(
    String chatId, {
    required int msgId,
    String emoji = '',
    String customEmojiId = '',
    bool remove = false,
    int threadId = 0,
    String? waJid,
    List<MessageReaction>? chosenReactions,
  }) async {
    final data = await _postJson('${_chat(chatId)}/react', {
      'msgId': msgId,
      'emoji': emoji,
      if (customEmojiId.isNotEmpty) 'customEmojiId': customEmojiId,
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
    await _postJson('${_chat(chatId)}/read', {
      if (threadId > 0) 'threadId': threadId,
      if (maxId > 0) 'maxId': maxId,
      if (waJid != null && waJid.isNotEmpty) 'waJid': waJid,
    });
  }

  /// Returns the new pin position (null when unpinned).
  Future<int?> setPinned(
    String chatId, {
    int threadId = 0,
    required bool pinned,
  }) async {
    final data = await _postJson('${_chat(chatId)}/pin', {
      'threadId': threadId,
      'pinned': pinned,
    });
    return (data['pinOrder'] as num?)?.toInt();
  }

  Future<void> reorderPins(List<String> keys) async {
    await _postJson('/api/chats/pins/reorder', {'order': keys});
  }

  Future<void> setArchived(
    String chatId, {
    int threadId = 0,
    required bool archived,
  }) async {
    await _postJson('${_chat(chatId)}/archive', {
      'threadId': threadId,
      'archived': archived,
    });
  }

  /// An empty [title] restores the original name.
  Future<void> renameChat(
    String chatId, {
    int threadId = 0,
    required String title,
  }) async {
    await _postJson('${_chat(chatId)}/rename', {
      'threadId': threadId,
      'title': title,
    });
  }

  /// [action]: `typing`, `record_audio` or `cancel`.
  Future<void> sendTyping(
    String chatId, {
    int threadId = 0,
    String action = 'typing',
  }) async {
    try {
      await _postJson('${_chat(chatId)}/typing', {
        if (threadId > 0) 'threadId': threadId,
        if (action != 'typing') 'action': action,
      });
    } catch (_) {}
  }

  Future<List<String>> fetchAvailableReactions() async {
    try {
      final data = await _getJson('/api/reactions/available');
      final top = (data['top'] as List? ?? const [])
          .map((e) => e.toString())
          .toList();
      if (top.isNotEmpty) return top;
      final avail = (data['available'] as List? ?? const [])
          .map((e) => e.toString())
          .toList();
      if (avail.isNotEmpty) return avail.take(12).toList();
    } catch (_) {}
    return const ['👍', '❤', '😂', '🔥', '🎉', '😢', '🙏', '👀'];
  }

  Future<StickerLibrary> fetchStickerLibrary() async {
    return StickerLibrary.fromJson(await _getJson('/api/stickers/packs'));
  }

  Future<List<StickerItem>> fetchStickerPackItems(String shortName) async {
    final data = await _getJson(
      '/api/stickers/tg/${Uri.encodeComponent(shortName)}',
    );
    return (data['stickers'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(StickerItem.fromJson)
        .toList();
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
      'docId': sticker.id,
      'accessHash': sticker.accessHash,
      'fileReferenceB64': sticker.fileReferenceB64,
      // The server replies to the topic root; the General topic has none.
      if (threadId > kGeneralTopicId) 'threadId': threadId,
      if (replyTo > 0) 'replyTo': replyTo,
    });
    final msg = _messageOf(data);
    if (msg == null || threadId <= 0 || msg.threadId > 0) return msg;
    return ChatMessage.fromJson({
      ...data['message'] as Map<String, dynamic>,
      'threadId': threadId,
    });
  }

  /// Fetches extended group info, members, forum topics, and active call state.
  /// WhatsApp bridge chats are topics of one bridge group: its info is not about the contact.
  Future<ChatInfoBundle> fetchChatInfo(
    ChatDialog chat, {
    bool fresh = false,
  }) async {
    String description = chat.description;
    int membersCount = chat.membersCount;
    var members = <GroupMember>[];
    var topics = <ForumTopic>[];
    var call = GroupCallState(active: chat.hasActiveCall);
    var isForum = chat.isForum;

    if (chat.kind == ChatKind.wa) {
      return ChatInfoBundle(
        description: description,
        membersCount: membersCount,
        call: call,
      );
    }
    final base = _chat(chat.chatId);

    try {
      final info = await _getJson('$base/info${fresh ? '?fresh=1' : ''}');
      description = (info['description'] ?? description).toString();
      membersCount = (info['membersCount'] as num?)?.toInt() ?? membersCount;
      isForum = isForum || info['isForum'] == true;
      if (info['call'] is Map<String, dynamic>) {
        call = GroupCallState.fromJson(info['call'] as Map<String, dynamic>);
      }
    } on UnauthorizedException {
      rethrow;
    } catch (_) {}

    final futures = <Future<void>>[];
    if (chat.kind == ChatKind.group || chat.kind == ChatKind.channel) {
      futures.add(() async {
        try {
          final mData = await _getJson('$base/members');
          members = (mData['members'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(GroupMember.fromJson)
              .toList();
        } catch (_) {}
      }());
    }
    if (isForum) {
      futures.add(() async {
        try {
          final tData = await _getJson('$base/topics');
          topics = (tData['topics'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(ForumTopic.fromJson)
              .where((t) => t.id > 0)
              .toList();
        } catch (_) {}
      }());
    }
    if (chat.supportsGroupCall) {
      futures.add(() async {
        try {
          final cData = await _getJson('$base/call');
          call = cData['call'] is Map<String, dynamic>
              ? GroupCallState.fromJson(cData['call'] as Map<String, dynamic>)
              : GroupCallState.fromJson(cData);
        } catch (_) {}
      }());
    }
    await Future.wait(futures);

    return ChatInfoBundle(
      description: description,
      membersCount: membersCount,
      members: members,
      topics: topics,
      call: call,
    );
  }

  /// `start | leave | mute | end`. Joining with audio needs WebRTC (the browser); the server
  /// answers 501 `webrtc_required` for `join` from this app.
  Future<GroupCallState> callAction(
    String chatId,
    String action, {
    bool? muted,
  }) async {
    final data = await _postJson('${_chat(chatId)}/call/$action', {
      'muted': ?muted,
    });
    if (data['call'] is Map<String, dynamic>) {
      return GroupCallState.fromJson(data['call'] as Map<String, dynamic>);
    }
    return GroupCallState.fromJson(data);
  }

  // ---- End-to-end encryption (keys live on the chat server, see chat/src/e2ee.js) ----

  Future<E2eeStatus> fetchE2eeStatus(String chatId, {int threadId = 0}) async {
    final qs = threadId > 0 ? '?threadId=$threadId' : '';
    return E2eeStatus.fromJson(await _getJson('${_chat(chatId)}/e2ee$qs'));
  }

  /// Direct chats: turns on the post-quantum key exchange (no passphrase needed).
  Future<E2eeStatus> enableE2ee(String chatId, {int threadId = 0}) async {
    return E2eeStatus.fromJson(
      await _postJson('${_chat(chatId)}/e2ee/enable', {
        if (threadId > 0) 'threadId': threadId,
      }),
    );
  }

  /// Adds a shared passphrase in the mobile-compatible format. [enable] = false only reads
  /// older messages with it; true also encrypts new messages.
  Future<E2eeStatus> setE2eePassphrase(
    String chatId,
    String passphrase, {
    required bool enable,
    bool currentlyEnabled = false,
    bool isDm = false,
    int threadId = 0,
  }) async {
    // Groups switch encryption on through /enable; everything else goes through /passphrase.
    final route = enable && !currentlyEnabled && !isDm
        ? 'enable'
        : 'passphrase';
    return E2eeStatus.fromJson(
      await _postJson('${_chat(chatId)}/e2ee/$route', {
        'passphrase': passphrase,
        'enable': enable,
        'compat': true,
        if (threadId > 0) 'threadId': threadId,
      }),
    );
  }

  Future<E2eeStatus> disableE2ee(String chatId, {int threadId = 0}) async {
    return E2eeStatus.fromJson(
      await _postJson('${_chat(chatId)}/e2ee/disable', {
        if (threadId > 0) 'threadId': threadId,
      }),
    );
  }

  Future<E2eeStatus> announceE2eeKey(String chatId) async {
    return E2eeStatus.fromJson(
      await _postJson('${_chat(chatId)}/e2ee/announce', {}),
    );
  }

  Future<E2eeStatus> verifyE2eePeer(
    String chatId,
    String fingerprintHex,
  ) async {
    return E2eeStatus.fromJson(
      await _postJson('${_chat(chatId)}/e2ee/verify', {
        'fingerprint': fingerprintHex,
      }),
    );
  }
}
