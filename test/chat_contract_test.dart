import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:noemt_chat/api/chat_api.dart';
import 'package:noemt_chat/auth/chat_auth.dart';
import 'package:noemt_chat/i18n/chat_errors.dart';
import 'package:noemt_chat/i18n/chat_l10n.dart';
import 'package:noemt_chat/models/chat_models.dart';

void main() {
  test(
    'SSO expiry and Telegram disconnect are distinct recoverable states',
    () {
      expect(
        () =>
            ChatApi.decodeResponse(http.Response('{"loginUrl":"/login"}', 401)),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(
        () =>
            ChatApi.decodeResponse(http.Response('{"needsTgAuth":true}', 401)),
        throwsA(isA<TelegramUnauthorizedException>()),
      );
      expect(
        () =>
            ChatApi.decodeResponse(http.Response('{"error":"Forbidden"}', 403)),
        throwsA(isA<UnauthorizedException>()),
      );
      expect(
        describeError(
          const ChatApiException(409, '', code: 'e2ee_state_mismatch'),
          const ChatL10n('de'),
        ),
        const ChatL10n('de').t('e2ee_state_changed'),
      );
    },
  );

  test('Encrypted messages and edits send the server encryption expectation and topic', () async {
    final requests = <http.Request>[];
    final client = MockClient((req) async {
      requests.add(req);
      return http.Response('{}', 200);
    });
    final api = ChatApi(
      auth: ChatAuthClient(store: MemoryCookieStore()),
      httpClient: client,
    );
    await api.sendMessage('123', text: 'secret', threadId: 7, e2ee: true);
    await api.editMessage('123', 9, 'edited', threadId: 7, e2ee: true);
    expect(jsonDecode(requests[0].body), {
      'text': 'secret',
      'threadId': 7,
      'e2ee': true,
    });
    expect(jsonDecode(requests[1].body), {
      'msgId': 9,
      'text': 'edited',
      'threadId': 7,
      'e2ee': true,
    });
    await api.setE2eePassphrase(
      '123',
      'long-passphrase',
      enable: true,
      isDm: true,
      threadId: 7,
    );
    expect(requests.last.url.path, '/api/chats/123/e2ee/passphrase');
    await api.setE2eePassphrase(
      '123',
      'long-passphrase',
      enable: true,
      threadId: 7,
    );
    expect(requests.last.url.path, '/api/chats/123/e2ee/enable');
  });

  test('Server-decrypted and locked encrypted messages keep distinct display state', () {
    final clear = ChatMessage.fromJson({
      'id': 1,
      'displayText': 'hello',
      'e2ee': {'state': 'decrypted'},
    });
    final locked = ChatMessage.fromJson({
      'id': 2,
      'displayText': '',
      'e2ee': {'state': 'locked'},
    });
    expect(clear.isEncrypted, isTrue);
    expect(clear.isLockedE2ee, isFalse);
    expect(locked.isLockedE2ee, isTrue);
  });

  test('Every literal UI translation exists in both account languages', () {
    final pattern = RegExp(r"\.t\('([^']+)'\)");
    for (final file
        in Directory('lib')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      for (final match in pattern.allMatches(file.readAsStringSync())) {
        final key = match.group(1)!;
        expect(
          ChatL10n.enStrings.containsKey(key),
          isTrue,
          reason: '${file.path}: $key missing in English',
        );
        expect(
          ChatL10n.deStrings.containsKey(key),
          isTrue,
          reason: '${file.path}: $key missing in German',
        );
      }
    }
  });
}
