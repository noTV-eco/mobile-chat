import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../models/chat_models.dart';

abstract class CookieStore {
  Future<({String? cookie, String? email})> read();
  Future<void> write({String? cookie, String? email});
  Future<void> clear();
}

class SecureCookieStore implements CookieStore {
  SecureCookieStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _cookieKey = 'noemt_sso_cookie';
  static const _emailKey = 'noemt_chat_email';

  final FlutterSecureStorage _storage;

  @override
  Future<({String? cookie, String? email})> read() async => (
        cookie: await _storage.read(key: _cookieKey),
        email: await _storage.read(key: _emailKey),
      );

  @override
  Future<void> write({String? cookie, String? email}) async {
    if (cookie != null) await _storage.write(key: _cookieKey, value: cookie);
    if (email != null) await _storage.write(key: _emailKey, value: email);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _cookieKey);
    await _storage.delete(key: _emailKey);
  }
}

class MemoryCookieStore implements CookieStore {
  String? _cookie;
  String? _email;

  @override
  Future<({String? cookie, String? email})> read() async => (cookie: _cookie, email: _email);

  @override
  Future<void> write({String? cookie, String? email}) async {
    if (cookie != null) _cookie = cookie;
    if (email != null) _email = email;
  }

  @override
  Future<void> clear() async {
    _cookie = null;
    _email = null;
  }
}

sealed class SsoLoginResult {
  const SsoLoginResult();
}

class SsoLoginSuccess extends SsoLoginResult {
  const SsoLoginSuccess(this.session);
  final ChatSession session;
}

class SsoLoginNeeds2fa extends SsoLoginResult {
  const SsoLoginNeeds2fa();
}

class SsoLoginError extends SsoLoginResult {
  const SsoLoginError(this.message);
  final String message;
}

sealed class TgSignInResult {
  const TgSignInResult();
}

class TgSignInSuccess extends TgSignInResult {
  const TgSignInSuccess(this.session);
  final ChatSession session;
}

class TgSignInNeedsPassword extends TgSignInResult {
  const TgSignInNeedsPassword(this.message);
  final String message;
}

class TgSignInError extends TgSignInResult {
  const TgSignInError(this.message);
  final String message;
}

class ChatAuthClient {
  ChatAuthClient({
    http.Client? httpClient,
    CookieStore? store,
    this.accountOrigin = kAccountOrigin,
    this.chatOrigin = kChatOrigin,
  })  : _http = httpClient ?? http.Client(),
        _store = store ?? SecureCookieStore();

  final http.Client _http;
  final CookieStore _store;
  final String accountOrigin;
  final String chatOrigin;

  String? _cookie;
  String? _email;

  String? get cookie => _cookie;
  String? get email => _email;

  Future<void> load() async {
    final stored = await _store.read();
    _cookie = stored.cookie;
    _email = stored.email;
  }

  /// Headers for authenticated requests to `chat.noemt.dev`.
  /// Includes `Origin: https://chat.noemt.dev` as enforced by `chat/src/access.js`
  /// on unsafe HTTP methods and WebSocket upgrades.
  Map<String, String> authHeaders([Map<String, String>? extra]) {
    final h = <String, String>{
      'Origin': chatOrigin,
      ...?extra,
    };
    if (_cookie != null && _cookie!.isNotEmpty) {
      h['Cookie'] = 'noemt_sso=$_cookie';
      h['X-SSO-Cookie'] = _cookie!;
    }
    return h;
  }

  void _captureCookies(http.BaseResponse resp) {
    final raw = resp.headers['set-cookie'];
    if (raw == null || raw.isEmpty) return;
    final m = RegExp(r'(?:^|,\s*)noemt_sso=([^;,\s]+)').firstMatch(raw);
    if (m != null) _cookie = m.group(1);
  }

  Future<ChatSession> checkSession() async {
    await load();
    if (_cookie == null || _cookie!.isEmpty) {
      return const ChatSession(ssoAuthenticated: false, tgAuthorized: false);
    }

    final statusResp = await _http.get(
      Uri.parse('$chatOrigin/api/auth/status'),
      headers: authHeaders({'Accept': 'application/json'}),
    );
    if (statusResp.statusCode == 401 || statusResp.statusCode == 403 || statusResp.statusCode == 302) {
      return const ChatSession(ssoAuthenticated: false, tgAuthorized: false);
    }
    if (statusResp.statusCode != 200) {
      return const ChatSession(ssoAuthenticated: false, tgAuthorized: false);
    }

    Map<String, dynamic> statusJson = {};
    try {
      statusJson = jsonDecode(statusResp.body) as Map<String, dynamic>;
    } catch (_) {
      return const ChatSession(ssoAuthenticated: false, tgAuthorized: false);
    }

    String? language;
    try {
      final langResp = await _http.get(
        Uri.parse('$chatOrigin/api/language'),
        headers: authHeaders({'Accept': 'application/json'}),
      );
      if (langResp.statusCode == 200) {
        final ld = jsonDecode(langResp.body) as Map<String, dynamic>;
        final lang = ld['language']?.toString();
        if (lang == 'en' || lang == 'de') language = lang;
      }
    } catch (_) {}

    final userMap = statusJson['user'];
    return ChatSession(
      ssoAuthenticated: true,
      tgAuthorized: statusJson['authorized'] == true,
      tgConfigured: statusJson['configured'] != false,
      email: _email,
      language: language,
      tgUser: userMap is Map<String, dynamic> ? TelegramUser.fromJson(userMap) : null,
    );
  }

  Future<SsoLoginResult> loginSso(String email, String password) async {
    _email = email.trim();
    final r = await _http.post(
      Uri.parse('$accountOrigin/sso/login'),
      headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
      body: jsonEncode({'email': _email, 'password': password}),
    );
    _captureCookies(r);
    await _store.write(cookie: _cookie, email: _email);

    Map<String, dynamic> body = {};
    try {
      body = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {}

    if (r.statusCode >= 400) {
      return SsoLoginError((body['error'] ?? 'Sign in failed (${r.statusCode})').toString());
    }
    if (body['requires2fa'] == true) {
      return const SsoLoginNeeds2fa();
    }
    final session = await checkSession();
    return session.ssoAuthenticated
        ? SsoLoginSuccess(session)
        : SsoLoginError((body['error'] ?? 'Could not establish chat session').toString());
  }

  Future<SsoLoginResult> verifySso2fa(String code) async {
    final req = http.Request('POST', Uri.parse('$accountOrigin/sso/2fa'))
      ..followRedirects = false
      ..headers.addAll(authHeaders({'Content-Type': 'application/x-www-form-urlencoded'}))
      ..bodyFields = {'code': code.trim()};
    final streamed = await _http.send(req);
    final resp = await http.Response.fromStream(streamed);
    _captureCookies(resp);
    await _store.write(cookie: _cookie, email: _email);

    final loc = resp.headers['location'] ?? '';
    if (loc.contains('error=')) {
      return SsoLoginError(Uri.decodeComponent(loc.split('error=').last.split('&').first));
    }
    final session = await checkSession();
    return session.ssoAuthenticated
        ? SsoLoginSuccess(session)
        : const SsoLoginError('2FA verification failed');
  }

  Future<SsoLoginResult> loginWithCookie(String rawCookie) async {
    var clean = rawCookie.trim();
    if (clean.startsWith('noemt_sso=')) {
      clean = clean.substring('noemt_sso='.length).split(';').first.trim();
    }
    _cookie = clean;
    await _store.write(cookie: _cookie);
    final session = await checkSession();
    if (session.ssoAuthenticated) return SsoLoginSuccess(session);
    await logoutSso();
    return const SsoLoginError('Invalid or expired session cookie');
  }

  Future<String?> sendTelegramCode(String phone) async {
    final r = await _http.post(
      Uri.parse('$chatOrigin/api/auth/send-code'),
      headers: authHeaders({'Content-Type': 'application/json', 'Accept': 'application/json'}),
      body: jsonEncode({'phone': phone.trim()}),
    );
    Map<String, dynamic> body = {};
    try {
      body = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {}
    if (r.statusCode >= 400) {
      return (body['error'] ?? 'Failed to send code (${r.statusCode})').toString();
    }
    return null;
  }

  Future<TgSignInResult> signInTelegram(String code, {String password = ''}) async {
    final payload = <String, dynamic>{'code': code.trim()};
    if (password.isNotEmpty) payload['password'] = password;
    final r = await _http.post(
      Uri.parse('$chatOrigin/api/auth/sign-in'),
      headers: authHeaders({'Content-Type': 'application/json', 'Accept': 'application/json'}),
      body: jsonEncode(payload),
    );
    Map<String, dynamic> body = {};
    try {
      body = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {}

    if (body['needsPassword'] == true) {
      return TgSignInNeedsPassword((body['error'] ?? '2FA password required.').toString());
    }
    if (r.statusCode >= 400) {
      return TgSignInError((body['error'] ?? 'Sign-in failed (${r.statusCode})').toString());
    }
    final session = await checkSession();
    if (session.tgAuthorized) return TgSignInSuccess(session);
    return const TgSignInError('Telegram session did not authorize');
  }

  Future<void> logoutTelegram() async {
    try {
      await _http.post(
        Uri.parse('$chatOrigin/api/auth/logout'),
        headers: authHeaders({'Content-Type': 'application/json'}),
        body: '{}',
      );
    } catch (_) {
      // Backend may not expose Telegram logout yet; ignore network/404 errors.
    }
  }

  Future<void> logoutSso() async {
    if (_cookie != null && _cookie!.isNotEmpty) {
      try {
        await _http.post(
          Uri.parse(kSsoLogoutUrl),
          headers: authHeaders({'Content-Type': 'application/json'}),
          body: '{}',
        );
      } catch (_) {
        // Clear local credentials even if server cannot be reached.
      }
    }
    _cookie = null;
    _email = null;
    await _store.clear();
  }
}
