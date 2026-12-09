import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:noemt_chat/api/chat_api.dart';
import 'package:noemt_chat/auth/chat_auth.dart';
import 'package:noemt_chat/crypto/chat_e2ee.dart';
import 'package:noemt_chat/i18n/chat_l10n.dart';
import 'package:noemt_chat/models/chat_models.dart';
import 'package:noemt_chat/theme.dart';
import 'package:noemt_chat/ui/chat_home_screen.dart';
import 'package:noemt_chat/ui/widgets/bubble.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget _home(MockClient client, {ThemeData? theme}) {
  final auth = ChatAuthClient(httpClient: client, store: MemoryCookieStore());
  return MaterialApp(
    theme: theme ?? NoemtChatTheme.light(),
    home: ChatHomeScreen(
      api: ChatApi(auth: auth, httpClient: client),
      auth: auth,
      e2ee: ChatE2eeService(store: MemoryE2eeKeyStore()),
      session: const ChatSession(ssoAuthenticated: true, tgAuthorized: true),
      l10n: const ChatL10n('en'),
      themeMode: ThemeMode.light,
      languageOverride: 'en',
      onThemeModeChanged: (_) {},
      onLanguageChanged: (_) {},
      onSessionChanged: (_) {},
      enableLiveSocket: false,
    ),
  );
}

void main() {
  group('jumbo emoji detection', () {
    test('one to three emoji are jumbo', () {
      expect(isJumboEmoji('🎉'), isTrue);
      expect(isJumboEmoji(' 👍🏽 '), isTrue);
      expect(isJumboEmoji('❤️'), isTrue);
      expect(isJumboEmoji('🇩🇪'), isTrue);
      expect(isJumboEmoji('👨‍👩‍👧'), isTrue);
      expect(isJumboEmoji('🔥🔥🔥'), isTrue);
    });

    test('text, digits and long runs are not', () {
      expect(isJumboEmoji(''), isFalse);
      expect(isJumboEmoji('ok 👍'), isFalse);
      expect(isJumboEmoji('123'), isFalse);
      expect(isJumboEmoji('🔥🔥🔥🔥'), isFalse);
      expect(isJumboEmoji('#'), isFalse);
    });
  });

  group('bubble border', () {
    const rect = Rect.fromLTWH(0, 0, 200, 60);

    test('needs no reserved space', () {
      expect(const BubbleBorder(outgoing: true).dimensions, EdgeInsets.zero);
    });

    test('runs tighten the sender-side corners', () {
      // Last bubble of a run: tight lower corner on the sender's side.
      expect(const BubbleBorder(outgoing: true).senderRadii, (12.0, 4.0));
      // Middle of a run: both sender-side corners joined.
      expect(
        const BubbleBorder(
          outgoing: false,
          tail: false,
          joinTop: true,
          joinBottom: true,
        ).senderRadii,
        (4.0, 4.0),
      );
      // A single bubble that continues below: only the bottom joins.
      expect(
        const BubbleBorder(
          outgoing: true,
          tail: false,
          joinBottom: true,
        ).senderRadii,
        (12.0, 4.0),
      );
      // The far corners stay round: the outgoing top-left is inside.
      expect(
        const BubbleBorder(outgoing: true)
            .getOuterPath(rect)
            .contains(const Offset(1, 1)),
        isFalse,
      );
      expect(
        const BubbleBorder(outgoing: true)
            .getOuterPath(rect)
            .contains(const Offset(198, 58)),
        isTrue,
      );
    });

    test('equal geometry compares equal', () {
      expect(
        const BubbleBorder(outgoing: true, joinTop: true),
        const BubbleBorder(outgoing: true, joinTop: true),
      );
      expect(
        const BubbleBorder(outgoing: true),
        isNot(const BubbleBorder(outgoing: false)),
      );
    });
  });

  group('palette', () {
    test('sender names stay readable on both themes', () {
      for (var i = 0; i < 40; i++) {
        final light = NoemtChatTheme.senderTextColor(Brightness.light, 's$i');
        expect(_contrast(light, Colors.white), greaterThanOrEqualTo(4.5));
        expect(
          _contrast(light, NoemtChatTheme.lightColors.surface),
          greaterThanOrEqualTo(4.5),
        );
        final dark = NoemtChatTheme.senderTextColor(Brightness.dark, 's$i');
        expect(
          _contrast(dark, NoemtChatTheme.darkColors.surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('white initials are readable on every avatar colour', () {
      for (final c in NoemtChatTheme.people) {
        expect(_contrast(Colors.white, c), greaterThanOrEqualTo(4.5));
      }
    });

    test('text on own bubbles meets 4.5:1', () {
      for (final colors in [
        NoemtChatTheme.lightColors,
        NoemtChatTheme.darkColors,
      ]) {
        expect(_contrast(colors.onOwn, colors.own), greaterThanOrEqualTo(4.5));
      }
    });
  });

  testWidgets('swiping a message to the left starts a reply', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = MockClient((req) async {
      if (req.url.path == '/api/chats') {
        return http.Response(
          jsonEncode({
            'chats': [
              {
                'key': '7:0',
                'chatId': '7',
                'title': 'Clara',
                'kind': 'dm',
                'lastMessage': 'Lunch?',
                'date': 1733500000,
              },
            ],
          }),
          200,
        );
      }
      if (req.url.path == '/api/chats/7/messages') {
        return http.Response(
          jsonEncode({
            'messages': [
              {
                'id': 1,
                'displayText': 'Lunch?',
                'date': 1733500000,
                'senderId': '7',
                'senderName': 'Clara',
              },
            ],
            'hasMore': false,
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    await tester.pumpWidget(_home(client));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clara'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Replying to'), findsNothing);
    await tester.drag(find.text('Lunch?').last, const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text('Replying to Clara'), findsOneWidget);
  });

  testWidgets('swiping a chat to the left archives it with undo', (
    tester,
  ) async {
    var archived = 0;
    final client = MockClient((req) async {
      if (req.url.path == '/api/chats') {
        return http.Response(
          jsonEncode({
            'chats': archived > 0
                ? []
                : [
                    {
                      'key': '1:0',
                      'chatId': '1',
                      'title': 'Alice',
                      'kind': 'dm',
                      'lastMessage': 'Hi',
                      'date': 1733500000,
                    },
                  ],
          }),
          200,
        );
      }
      if (req.url.path.contains('archive')) archived++;
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    await tester.pumpWidget(_home(client, theme: NoemtChatTheme.dark()));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Alice'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(archived, 1);
    expect(find.text('Alice'), findsNothing);
    expect(find.text('Conversation archived'), findsOneWidget);
    expect(find.widgetWithText(SnackBarAction, 'Undo'), findsOneWidget);
  });

  testWidgets('pinned chats get their own section in the inbox', (
    tester,
  ) async {
    final client = MockClient((req) async {
      if (req.url.path == '/api/chats') {
        return http.Response(
          jsonEncode({
            'chats': [
              {
                'key': '1:0',
                'chatId': '1',
                'title': 'Pinned pal',
                'kind': 'dm',
                'pinned': true,
                'date': 1733500100,
                'unreadCount': 2,
              },
              {
                'key': '2:0',
                'chatId': '2',
                'title': 'Someone',
                'kind': 'group',
                'date': 1733500000,
              },
            ],
          }),
          200,
        );
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });
    await tester.pumpWidget(_home(client));
    await tester.pumpAndSettle();
    expect(find.text('Pinned'), findsOneWidget);
    expect(find.text('All chats'), findsOneWidget);
  });
}
