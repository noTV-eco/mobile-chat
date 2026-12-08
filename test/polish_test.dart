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
import 'package:noemt_chat/ui/login_screen.dart';
import 'package:noemt_chat/ui/widgets/chat_avatar.dart';
import 'package:noemt_chat/ui/widgets/state_views.dart';

double _luminance(Color c) => c.computeLuminance();

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget _home({
  required MockClient client,
  ChatL10n l10n = const ChatL10n('en'),
  ThemeData? theme,
}) {
  final auth = ChatAuthClient(httpClient: client, store: MemoryCookieStore());
  return MaterialApp(
    theme: theme ?? NoemtChatTheme.light(),
    home: ChatHomeScreen(
      api: ChatApi(auth: auth, httpClient: client),
      auth: auth,
      e2ee: ChatE2eeService(store: MemoryE2eeKeyStore()),
      session: const ChatSession(ssoAuthenticated: true, tgAuthorized: true),
      l10n: l10n,
      themeMode: ThemeMode.light,
      languageOverride: l10n.lang,
      onThemeModeChanged: (_) {},
      onLanguageChanged: (_) {},
      onSessionChanged: (_) {},
      enableLiveSocket: false,
    ),
  );
}

void main() {
  group('relative time formatting', () {
    final now = DateTime(2026, 12, 8, 15, 30); // Tuesday
    const en = ChatL10n('en');
    const de = ChatL10n('de');

    test('today shows the clock time', () {
      expect(
        en.relativeListTime(DateTime(2026, 12, 8, 9, 5), now: now),
        '09:05',
      );
    });

    test('yesterday is named', () {
      final y = DateTime(2026, 12, 7, 23, 59);
      expect(en.relativeListTime(y, now: now), 'Yesterday');
      expect(de.relativeListTime(y, now: now), 'Gestern');
    });

    test('within a week shows the weekday', () {
      final thu = DateTime(2026, 12, 3, 12); // Thursday
      expect(en.relativeListTime(thu, now: now), 'Thu');
      expect(de.relativeListTime(thu, now: now), 'Do');
    });

    test('this year shows a short date, older a full date', () {
      expect(en.relativeListTime(DateTime(2026, 3, 1), now: now), '03/01');
      expect(de.relativeListTime(DateTime(2026, 3, 1), now: now), '01.03.');
      expect(en.relativeListTime(DateTime(2025, 3, 1), now: now), '2025-03-01');
      expect(de.relativeListTime(DateTime(2025, 3, 1), now: now), '01.03.2025');
    });

    test('day separator labels', () {
      expect(en.dayLabel(DateTime(2026, 12, 8, 1), now: now), 'Today');
      expect(de.dayLabel(DateTime(2026, 12, 7, 1), now: now), 'Gestern');
      expect(de.dayLabel(DateTime(2026, 11, 1), now: now), '01.11.2026');
    });

    test('durations and unread badge text', () {
      expect(ChatL10n.duration(const Duration(seconds: 7)), '0:07');
      expect(ChatL10n.duration(const Duration(minutes: 2, seconds: 5)), '2:05');
      expect(ChatL10n.duration(const Duration(seconds: -3)), '0:00');
      expect(ChatL10n.unreadLabel(5), '5');
      expect(ChatL10n.unreadLabel(150), '99+');
    });
  });

  test('avatar initials keep emoji and accents whole', () {
    expect(ChatAvatar.initialsFor('Dev Team'), 'DT');
    expect(ChatAvatar.initialsFor('  ömer  '), 'Ö');
    expect(ChatAvatar.initialsFor('👨‍👩‍👧 Family'), '👨‍👩‍👧F');
    expect(ChatAvatar.initialsFor(''), '?');
  });

  group('theme', () {
    test('light and dark themes carry chat colors and readable primary', () {
      for (final theme in [NoemtChatTheme.light(), NoemtChatTheme.dark()]) {
        expect(theme.extension<ChatColors>(), isNotNull);
        final scheme = theme.colorScheme;
        expect(
          _contrast(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(3.0),
        );
      }
      final light = NoemtChatTheme.light().colorScheme;
      expect(_contrast(light.primary, Colors.white), greaterThanOrEqualTo(4.5));
    });
  });

  group('state views', () {
    testWidgets('StateMessage shows title, message and fires its action', (
      tester,
    ) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StateMessage(
              icon: Icons.cloud_off,
              title: 'Could not load',
              message: 'Check your connection',
              actionLabel: 'Retry',
              onAction: () => tapped++,
              isError: true,
            ),
          ),
        ),
      );
      expect(find.text('Could not load'), findsOneWidget);
      expect(find.text('Check your connection'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(tapped, 1);
    });

    testWidgets('StateMessage does not overflow at 320dp and 2x text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 480),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: StateMessage(
                icon: Icons.forum_outlined,
                title: ChatL10n('de').t('select_conversation'),
                message: ChatL10n('de').t('select_conversation_hint'),
                actionLabel: ChatL10n('de').t('retry'),
                onAction: () {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('confirmAction resolves true only on confirm', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      var result = confirmAction(
        ctx,
        title: 'Delete?',
        confirmLabel: 'Delete',
        cancelLabel: 'Cancel',
        destructive: true,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);

      result = confirmAction(
        ctx,
        title: 'Delete?',
        confirmLabel: 'Delete',
        cancelLabel: 'Cancel',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);
    });
  });

  group('login', () {
    testWidgets('sign-in button waits for credentials and shows errors', (
      tester,
    ) async {
      final client = MockClient(
        (_) async => http.Response(jsonEncode({'error': 'nope'}), 401),
      );
      final auth = ChatAuthClient(
        httpClient: client,
        store: MemoryCookieStore(),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: NoemtChatTheme.light(),
          home: ChatLoginScreen(
            auth: auth,
            l10n: const ChatL10n('en'),
            onAuthenticated: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      FilledButton button() =>
          tester.widget<FilledButton>(find.byType(FilledButton));
      expect(find.byType(Image), findsOneWidget); // brand logo
      expect(button().onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('email')),
        'owner@noemt.dev',
      );
      await tester.pump();
      expect(button().onPressed, isNull);

      await tester.enterText(find.byKey(const ValueKey('password')), 'secret');
      await tester.pump();
      expect(button().onPressed, isNotNull);

      // Password reveal toggle.
      expect(find.byTooltip('Show password'), findsOneWidget);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);

      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.text('Sign-in failed.'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    });

    testWidgets('login fits a 320dp phone at 2x text without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = ChatAuthClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        store: MemoryCookieStore(),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: NoemtChatTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: ChatLoginScreen(
            auth: auth,
            l10n: const ChatL10n('de'),
            onAuthenticated: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('chat list states', () {
    testWidgets('empty inbox explains itself and offers refresh', (
      tester,
    ) async {
      var chatCalls = 0;
      final client = MockClient((req) async {
        if (req.url.path == '/api/chats') chatCalls++;
        return http.Response(jsonEncode({'chats': []}), 200);
      });
      await tester.pumpWidget(_home(client: client));
      await tester.pumpAndSettle();

      expect(find.text('No conversations yet.'), findsOneWidget);
      final before = chatCalls;
      await tester.tap(find.widgetWithText(FilledButton, 'Refresh'));
      await tester.pumpAndSettle();
      expect(chatCalls, before + 1);
    });

    testWidgets('load failure shows an error state with retry', (tester) async {
      var fail = true;
      final client = MockClient((req) async {
        if (req.url.path == '/api/chats') {
          return fail
              ? http.Response(jsonEncode({'error': 'boom'}), 500)
              : http.Response(
                  jsonEncode({
                    'chats': [
                      {
                        'key': '1:0',
                        'chatId': '1',
                        'title': 'Alice',
                        'kind': 'dm',
                        'lastMessage': 'Hi',
                        'date': 1733500000,
                        'unreadCount': 250,
                      },
                    ],
                  }),
                  200,
                );
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      await tester.pumpWidget(_home(client: client));
      await tester.pumpAndSettle();

      expect(find.text('Could not load conversations.'), findsOneWidget);
      fail = false;
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('99+'), findsOneWidget);
    });

    testWidgets('search without matches offers to clear the search', (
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
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      await tester.pumpWidget(
        _home(client: client, l10n: const ChatL10n('de')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Keine passenden Unterhaltungen.'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Suche löschen'));
      await tester.pumpAndSettle();
      expect(find.text('Alice'), findsOneWidget);
    });

    testWidgets('long-press menu archives with an undo snackbar', (
      tester,
    ) async {
      final archiveCalls = <bool>[];
      final client = MockClient((req) async {
        if (req.url.path == '/api/chats') {
          return http.Response(
            jsonEncode({
              'chats': [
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
        if (req.url.path.contains('archive')) {
          final body = req.body.isNotEmpty ? jsonDecode(req.body) : {};
          archiveCalls.add(body is Map && body['archived'] != false);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      await tester.pumpWidget(_home(client: client));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Alice'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive'));
      await tester.pumpAndSettle();

      expect(find.text('Conversation archived'), findsOneWidget);
      expect(find.widgetWithText(SnackBarAction, 'Undo'), findsOneWidget);
      expect(archiveCalls, isNotEmpty);
    });
  });

  testWidgets(
    'phone at 320dp and 2x text: list and conversation do not overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final client = MockClient((req) async {
        if (req.url.path == '/api/chats') {
          return http.Response(
            jsonEncode({
              'chats': [
                {
                  'key': '100:0',
                  'chatId': '100',
                  'title': 'A very long group name that never ends at all',
                  'kind': 'group',
                  'membersCount': 12,
                  'pinned': true,
                  'lastMessage': 'Some long preview text that must be cut off',
                  'date': 1733500100,
                  'unreadCount': 3,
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
                  'displayText':
                      'Hello there, this is a fairly long message body.',
                  'date': 1733500000,
                  'out': false,
                  'senderId': '50',
                  'senderName': 'Clara with a long surname',
                  'fwdFrom': {'name': 'Somebody else entirely'},
                },
                {
                  'id': 2,
                  'displayText': 'Reply',
                  'date': 1733500050,
                  'out': true,
                  'edited': true,
                },
              ],
              'hasMore': true,
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      final auth = ChatAuthClient(
        httpClient: client,
        store: MemoryCookieStore(),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: NoemtChatTheme.dark(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: ChatHomeScreen(
            api: ChatApi(auth: auth, httpClient: client),
            auth: auth,
            e2ee: ChatE2eeService(store: MemoryE2eeKeyStore()),
            session: const ChatSession(
              ssoAuthenticated: true,
              tgAuthorized: true,
            ),
            l10n: const ChatL10n('de'),
            themeMode: ThemeMode.dark,
            languageOverride: 'de',
            onThemeModeChanged: (_) {},
            onLanguageChanged: (_) {},
            onSessionChanged: (_) {},
            enableLiveSocket: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.textContaining('A very long group name'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Hello there'), findsOneWidget);
      // Narrow header folds search and encryption into an overflow menu.
      expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);
      expect(find.byTooltip('Zurück'), findsOneWidget);
      expect(find.byTooltip('Sprachnachricht aufnehmen'), findsOneWidget);

      // Typing swaps the microphone for the send button.
      await tester.enterText(find.byType(TextField).last, 'Hi');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Nachricht senden'), findsOneWidget);

      // System back returns to the list.
      await tester.tap(find.byTooltip('Zurück'));
      await tester.pumpAndSettle();
      expect(find.textContaining('A very long group name'), findsOneWidget);
    },
  );
}
