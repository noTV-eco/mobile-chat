import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:noemt_chat/api/chat_api.dart';
import 'package:noemt_chat/auth/chat_auth.dart';
import 'package:noemt_chat/crypto/chat_e2ee.dart';
import 'package:noemt_chat/i18n/chat_l10n.dart';
import 'package:noemt_chat/models/chat_models.dart';
import 'package:noemt_chat/services/chat_ws_service.dart';
import 'package:noemt_chat/ui/chat_home_screen.dart';
import 'package:noemt_chat/ui/login_screen.dart';

class _FakeWebSocketChannel implements WebSocketChannel {
  _FakeWebSocketChannel(this._incoming, this._outgoing);

  final StreamController<dynamic> _incoming;
  final StreamController<dynamic> _outgoing;

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _FakeWebSocketSink(_outgoing);

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;

  @override
  Future<void> get ready => Future.value();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWebSocketSink implements WebSocketSink {
  _FakeWebSocketSink(this._ctrl);
  final StreamController<dynamic> _ctrl;

  @override
  void add(dynamic data) => _ctrl.add(data);

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _ctrl.addError(error, stackTrace);

  @override
  Future<dynamic> addStream(Stream<dynamic> stream) => _ctrl.addStream(stream);

  @override
  Future<dynamic> close([int? closeCode, String? closeReason]) => _ctrl.close();

  @override
  Future<dynamic> get done => _ctrl.done;
}

void main() {
  test('Bilingual localization has exact English/German key parity', () {
    expect(
      ChatL10n.enStrings.keys.toSet(),
      equals(ChatL10n.deStrings.keys.toSet()),
    );
    expect(ChatL10n.resolve(accountLang: 'de').t('filter_group'), 'Gruppen');
    expect(ChatL10n.resolve(accountLang: 'en').t('filter_group'), 'Groups');
    expect(
      ChatL10n.resolve(deviceLocale: const Locale('de', 'DE')).isGerman,
      isTrue,
    );
    expect(
      ChatL10n.resolve(deviceLocale: const Locale('en', 'US')).isGerman,
      isFalse,
    );
  });

  test('ChatDialog, ChatMessage, and ChatWsEvent JSON parsing', () {
    final dialog = ChatDialog.fromJson({
      'key': '-100123:42',
      'chatId': '-100123',
      'threadId': 42,
      'title': 'Alice (WA)',
      'kind': 'wa',
      'waJid': '491234@s.whatsapp.net',
      'hasPhoto': true,
      'pinned': true,
      'pinOrder': 0,
      'unreadCount': 4,
      'date': 1733500000,
    });
    expect(dialog.kind, ChatKind.wa);
    expect(dialog.pinned, isTrue);
    expect(dialog.unreadCount, 4);
    expect(
      dialog.avatarUrl(),
      'https://chat.noemt.dev/api/avatar/wa/491234%40s.whatsapp.net',
    );

    final msg = ChatMessage.fromJson({
      'id': 901,
      'text': 'Hello world',
      'displayText': 'Hello world',
      'date': 1733500123,
      'edited': true,
      'out': false,
      'senderId': '777',
      'senderName': 'Bob',
      'hasMedia': true,
      'mediaType': 'voice',
      'mediaDuration': 12.4,
      'reactions': [
        {'kind': 'emoji', 'emoji': '🔥', 'count': 2, 'chosen': true},
      ],
      'replyTo': 880,
      'replyPreview': {'id': 880, 'senderName': 'You', 'text': 'Original'},
    });
    expect(msg.edited, isTrue);
    expect(msg.mediaType, 'voice');
    expect(msg.reactions.single.emoji, '🔥');
    expect(msg.reactions.single.chosen, isTrue);
    expect(msg.replyPreview?.text, 'Original');
    expect(
      msg.mediaUrl('-100123', thumb: true),
      'https://chat.noemt.dev/api/media/-100123/901?thumb=1',
    );

    final wsNew = ChatWsEvent.tryParse({
      'type': 'new_message',
      'chatId': '-100123',
      'threadId': 42,
      'message': {'id': 902, 'displayText': 'Ping', 'date': 1733500200},
    });
    expect(wsNew, isA<WsNewMessage>());
    expect((wsNew as WsNewMessage).message.id, 902);

    final wsTyping = ChatWsEvent.tryParse({
      'type': 'typing',
      'chatId': '-100123',
      'threadId': 0,
      'senderName': 'Bob',
    });
    expect(wsTyping, isA<WsTyping>());
    expect((wsTyping as WsTyping).senderName, 'Bob');

    final wsCall = ChatWsEvent.tryParse({
      'type': 'group_call',
      'chatId': '-100123',
      'call': {
        'active': true,
        'participantsCount': 3,
        'joined': true,
        'muted': false,
      },
    });
    expect(wsCall, isA<WsCallUpdate>());
    expect((wsCall as WsCallUpdate).call.participantsCount, 3);
  });

  test('ChatE2eeService encrypts/decrypts 🔒 [noemt-e2ee:v1:...] and supports packed/JSON envelopes', () async {
    final store = MemoryE2eeKeyStore();
    final e2ee = ChatE2eeService(store: store);

    await e2ee.unlockChat('123:0', 'correct-horse-battery-staple');
    expect(e2ee.isUnlocked('123:0'), isTrue);

    final encrypted = await e2ee.encrypt(
      'Secret message 🚀',
      'correct-horse-battery-staple',
    );
    expect(ChatE2eeService.isEncryptedText(encrypted), isTrue);
    expect(encrypted.startsWith('🔒 [noemt-e2ee:v1:'), isTrue);
    expect(encrypted.endsWith(']'), isTrue);

    final clear = await e2ee.decrypt(encrypted, 'correct-horse-battery-staple');
    expect(clear, 'Secret message 🚀');
    expect(await e2ee.decrypt(encrypted, 'wrong-passphrase'), isNull);

    // Also verify packed binary format compatibility: base64(salt[16] || iv[12] || ct || tag[16])
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 100000,
      bits: 256,
    );
    final salt = Uint8List.fromList(List.generate(16, (i) => i + 1));
    final iv = Uint8List.fromList(List.generate(12, (i) => i + 20));
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode('demo-key')),
      nonce: salt,
    );
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode('Packed hello'),
      secretKey: key,
      nonce: iv,
    );
    final packed =
        Uint8List(16 + 12 + box.cipherText.length + box.mac.bytes.length)
          ..setAll(0, salt)
          ..setAll(16, iv)
          ..setAll(28, box.cipherText)
          ..setAll(28 + box.cipherText.length, box.mac.bytes);
    final packedEnvelope = '🔒 [noemt-e2ee:v1:${base64Encode(packed)}]';
    expect(await e2ee.decrypt(packedEnvelope, 'demo-key'), 'Packed hello');

    e2ee.lockChatInMemory('123:0');
    expect(e2ee.isUnlocked('123:0'), isFalse);
    expect(await e2ee.loadChatKey('123:0'), isTrue);
    await e2ee.clearChatKey('123:0');
    expect(await e2ee.loadChatKey('123:0'), isFalse);
  });

  test('ChatAuthClient sends Origin + Cookie, handles Telegram 2FA, and revokes SSO on logout', () async {
    final store = MemoryCookieStore();
    await store.write(cookie: 'sso_tok', email: 'owner@noemt.dev');
    var logoutCalled = false;

    final client = MockClient((req) async {
      if (req.url.host == 'chat.noemt.dev') {
        expect(req.headers['Origin'], 'https://chat.noemt.dev');
        expect(req.headers['Cookie'], 'noemt_sso=sso_tok');
      }
      if (req.url.path == '/api/auth/send-code') {
        expect(jsonDecode(req.body)['phone'], '+491701234567');
        return http.Response(jsonEncode({'ok': true}), 200);
      }
      if (req.url.path == '/api/auth/sign-in') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if ((body['password'] ?? '').toString().isEmpty) {
          return http.Response(
            jsonEncode({
              'needsPassword': true,
              'error': '2FA password required.',
            }),
            401,
          );
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      }
      if (req.url.path == '/api/auth/status') {
        return http.Response(
          jsonEncode({
            'authorized': true,
            'configured': true,
            'user': {'id': '42', 'firstName': 'Ada', 'username': 'ada'},
          }),
          200,
        );
      }
      if (req.url.path == '/api/language') {
        return http.Response(jsonEncode({'language': 'de'}), 200);
      }
      if (req.url.toString() == kSsoLogoutUrl) {
        logoutCalled = true;
        expect((await store.read()).cookie, 'sso_tok');
        return http.Response('{}', 200);
      }
      return http.Response('{}', 200);
    });

    final auth = ChatAuthClient(httpClient: client, store: store);
    await auth.load();

    expect(await auth.sendTelegramCode('+491701234567'), isNull);
    final step1 = await auth.signInTelegram('12345');
    expect(step1, isA<TgSignInNeedsPassword>());

    final step2 = await auth.signInTelegram('12345', password: 'cloud-secret');
    expect(step2, isA<TgSignInSuccess>());
    final session = (step2 as TgSignInSuccess).session;
    expect(session.tgAuthorized, isTrue);
    expect(session.language, 'de');
    expect(session.tgUser?.displayName, 'Ada');

    await auth.logoutSso();
    expect(logoutCalled, isTrue);
    expect((await store.read()).cookie, isNull);
  });

  test('ChatApi calls chat endpoints with canonical payloads and graceful chatInfo fallback', () async {
    final recorded = <String, Map<String, dynamic>>{};
    final client = MockClient((req) async {
      expect(req.headers['Origin'], 'https://chat.noemt.dev');
      if (req.method == 'POST') {
        recorded[req.url.path] = jsonDecode(req.body) as Map<String, dynamic>;
      }
      if (req.url.path == '/api/chats/100/send') {
        return http.Response(
          jsonEncode({
            'ok': true,
            'message': {
              'id': 55,
              'displayText': 'Hi there',
              'out': true,
              'date': 1733500500,
            },
          }),
          200,
        );
      }
      if (req.url.path == '/api/chats/100/react') {
        return http.Response(
          jsonEncode({
            'ok': true,
            'reactions': [
              {'kind': 'emoji', 'emoji': '👍', 'count': 1, 'chosen': true},
            ],
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (req.url.path == '/api/chats/100/call/join') {
        return http.Response(
          jsonEncode({
            'call': {
              'active': true,
              'joined': true,
              'muted': false,
              'participantsCount': 2,
            },
          }),
          200,
        );
      }
      if (req.url.path.endsWith('/info') ||
          req.url.path.endsWith('/members') ||
          req.url.path.endsWith('/call')) {
        return http.Response(jsonEncode({'error': 'Not found'}), 404);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });

    final store = MemoryCookieStore();
    await store.write(cookie: 'tok');
    final auth = ChatAuthClient(httpClient: client, store: store);
    await auth.load();
    final api = ChatApi(auth: auth, httpClient: client);

    final sent = await api.sendMessage('100', text: 'Hi there', replyTo: 12);
    expect(sent?.id, 55);
    expect(recorded['/api/chats/100/send'], {
      'text': 'Hi there',
      'replyTo': 12,
    });

    await api.editMessage('100', 55, 'Edited');
    expect(recorded['/api/chats/100/edit'], {'msgId': 55, 'text': 'Edited'});

    await api.deleteMessages('100', [55]);
    expect(recorded['/api/chats/100/delete'], {
      'msgIds': [55],
    });

    final reacts = await api.react('100', msgId: 55, emoji: '👍');
    expect(reacts.single.emoji, '👍');

    final call = await api.callAction('100', 'join');
    expect(call.joined, isTrue);
    expect(call.participantsCount, 2);

    const dialog = ChatDialog(
      key: '100:0',
      chatId: '100',
      threadId: 0,
      title: 'Team',
      kind: ChatKind.group,
      membersCount: 7,
    );
    final info = await api.fetchChatInfo(dialog);
    expect(info.membersCount, 7);
    expect(info.members, isEmpty);
  });

  test(
    'ChatWsService computes exponential backoff and streams decoded events',
    () async {
      expect(ChatWsService.backoffForAttempt(0), const Duration(seconds: 1));
      expect(ChatWsService.backoffForAttempt(1), const Duration(seconds: 2));
      expect(ChatWsService.backoffForAttempt(2), const Duration(seconds: 4));
      expect(ChatWsService.backoffForAttempt(5), const Duration(seconds: 30));

      final incoming = StreamController<dynamic>();
      final outgoing = StreamController<dynamic>();
      Map<String, dynamic>? capturedHeaders;

      final store = MemoryCookieStore();
      await store.write(cookie: 'ws_cookie');
      final auth = ChatAuthClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        store: store,
      );
      await auth.load();

      final ws = ChatWsService(
        auth: auth,
        channelFactory: (uri, headers) {
          capturedHeaders = headers;
          return _FakeWebSocketChannel(incoming, outgoing);
        },
      );

      final received = <ChatWsEvent>[];
      final sub = ws.events.listen(received.add);
      ws.start();

      expect(capturedHeaders?['Origin'], 'https://chat.noemt.dev');
      expect(capturedHeaders?['Cookie'], 'noemt_sso=ws_cookie');

      incoming.add(
        jsonEncode({
          'type': 'typing',
          'chatId': '100',
          'threadId': 0,
          'senderName': 'Alice',
        }),
      );
      await Future<void>.delayed(Duration.zero);

      expect(received, hasLength(1));
      expect(received.single, isA<WsTyping>());

      await sub.cancel();
      ws.dispose();
      await incoming.close();
    },
  );

  testWidgets(
    'ChatHomeScreen adapts between Phone single-pane, Tablet 2-pane, and Wide Tablet 3-pane',
    (tester) async {
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/chats') {
          return http.Response(
            jsonEncode({
              'chats': [
                {
                  'key': '100:0',
                  'chatId': '100',
                  'threadId': 0,
                  'title': 'Dev Team',
                  'kind': 'group',
                  'membersCount': 5,
                  'pinned': true,
                  'lastMessage': 'Build green',
                  'date': 1733500100,
                  'unreadCount': 2,
                },
                {
                  'key': '200:9',
                  'chatId': '200',
                  'threadId': 9,
                  'title': 'Mom WhatsApp',
                  'kind': 'wa',
                  'waJid': '49111@s.whatsapp.net',
                  'lastMessage': 'Dinner at 7',
                  'date': 1733500000,
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path == '/api/chats/100/messages') {
          return http.Response(
            jsonEncode({
              'messages': [
                {
                  'id': 1,
                  'displayText': 'Build green',
                  'date': 1733500100,
                  'out': false,
                  'senderId': '50',
                  'senderName': 'Clara',
                },
              ],
              'hasMore': false,
            }),
            200,
          );
        }
        if (req.url.path == '/api/reactions/available') {
          return http.Response(
            jsonEncode({
              'top': ['👍', '❤'],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final auth = ChatAuthClient(
        httpClient: mockClient,
        store: MemoryCookieStore(),
      );
      final api = ChatApi(auth: auth, httpClient: mockClient);
      final e2ee = ChatE2eeService(store: MemoryE2eeKeyStore());
      const session = ChatSession(
        ssoAuthenticated: true,
        tgAuthorized: true,
        email: 'owner@noemt.dev',
      );
      const l10n = ChatL10n('en');

      // 1. Phone layout (< 600px): shows chat list only until a chat is tapped
      tester.view.physicalSize = const Size(420, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: ChatHomeScreen(
            api: api,
            auth: auth,
            e2ee: e2ee,
            session: session,
            l10n: l10n,
            themeMode: ThemeMode.dark,
            languageOverride: 'en',
            onThemeModeChanged: (_) {},
            onLanguageChanged: (_) {},
            onSessionChanged: (_) {},
            enableLiveSocket: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dev Team'), findsOneWidget);
      expect(find.text('Mom WhatsApp'), findsOneWidget);
      expect(find.text('Select a conversation'), findsNothing);

      // Filter by WhatsApp
      await tester.drag(find.byType(ListView).first, const Offset(-240, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.text('Mom WhatsApp'), findsOneWidget);
      expect(find.text('Dev Team'), findsNothing);

      // Back to All
      await tester.drag(find.byType(ListView).first, const Offset(600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();

      // 2. Tablet 2-pane layout (>= 600px)
      tester.view.physicalSize = const Size(800, 900);
      await tester.pumpAndSettle();
      expect(find.text('Select a conversation'), findsOneWidget);

      // Select Dev Team on wide tablet (>= 1024px) and open Room Details 3rd pane
      tester.view.physicalSize = const Size(1240, 900);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dev Team'));
      await tester.pumpAndSettle();
      expect(find.text('Clara'), findsOneWidget);

      await tester.tap(find.byTooltip('Details'));
      await tester.pumpAndSettle();
      expect(find.text('End-to-end encryption'), findsOneWidget);
      expect(find.text('Voice chat'), findsOneWidget);
    },
  );

  testWidgets(
    'ChatLoginScreen shows Telegram login when SSO is already authenticated',
    (tester) async {
      final mockClient = MockClient(
        (_) async => http.Response(jsonEncode({'ok': true}), 200),
      );
      final auth = ChatAuthClient(
        httpClient: mockClient,
        store: MemoryCookieStore(),
      );
      const ssoOnlySession = ChatSession(
        ssoAuthenticated: true,
        tgAuthorized: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ChatLoginScreen(
            auth: auth,
            l10n: const ChatL10n('de'),
            initialSession: ssoOnlySession,
            onAuthenticated: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Telegram verbinden'), findsOneWidget);
      expect(find.text('Anmeldecode senden'), findsOneWidget);
    },
  );
}
