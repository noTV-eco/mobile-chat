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
  Future<({String? cookie, String? email})> read() async =>
      (cookie: _cookie, email: _email);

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

/// [message] is text from the server (already localized by SSO where it can); when it is empty
/// the UI shows the translation of [code].
class SsoLoginError extends SsoLoginResult {
  const SsoLoginError(this.code, [this.message = '']);
  final String code;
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
  const TgSignInNeedsPassword();
}

class TgSignInError extends TgSignInResult {
  const TgSignInError(this.code, [this.message = '']);
  final String code;
  final String message;
}

/// Thrown when the chat server cannot be reached at all (no network, DNS, TLS, timeout).
class ChatNetworkException implements Exception {
  const ChatNetworkException([this.cause]);
  final Object? cause;

  @override
  String toString() => 'Network error: $cause';
}

class ChatAuthClient {
  ChatAuthClient({
    http.Client? httpClient,
    CookieStore? store,
    this.accountOrigin = kAccountOrigin,
    this.chatOrigin = kChatOrigin,
  }) : _http = httpClient ?? http.Client(),
       _store = store ?? SecureCookieStore();

  static const _ssoCookieName = 'noemt_sso';
  static const _pending2faCookieName = 'noemt_2fa_pending';

  final http.Client _http;
  final CookieStore _store;
  final String accountOrigin;
  final String chatOrigin;

  String? _cookie;
  String? _email;

  /// Short-lived cookie the SSO server sets between the password and the 2FA step.
  String? _pending2fa;

  /// Language for server-side messages (SSO localizes its errors from `Accept-Language`).
  String language = 'en';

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
    final h = <String, String>{'Origin': chatOrigin, ...?extra};
    if (_cookie != null && _cookie!.isNotEmpty) {
      h['Cookie'] = '$_ssoCookieName=$_cookie';
    }
    return h;
  }

  Map<String, String> _accountHeaders([Map<String, String>? extra]) => {
    'Accept': 'application/json',
    'Accept-Language': language,
    ...?extra,
  };

  /// Reads `name=value` from (possibly comma-joined) `Set-Cookie` headers. An empty value
  /// (a cookie being cleared) yields null.
  static String? cookieFromSetCookie(String? raw, String name) {
    if (raw == null || raw.isEmpty) return null;
    final m = RegExp('(?:^|[,;]\\s*)${RegExp.escape(name)}=([^;,\\s]*)')
        .firstMatch(raw);
    final v = m?.group(1);
    return (v == null || v.isEmpty) ? null : v;
  }

  void _captureCookies(http.BaseResponse resp) {
    final raw = resp.headers['set-cookie'];
    final sso = cookieFromSetCookie(raw, _ssoCookieName);
    if (sso != null) _cookie = sso;
    final pending = cookieFromSetCookie(raw, _pending2faCookieName);
    if (pending != null) _pending2fa = pending;
  }

  Future<http.Response> _guard(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(const Duration(seconds: 30));
    } on Exception catch (e) {
      throw ChatNetworkException(e);
    }
  }

  static Map<String, dynamic> _json(http.Response r) {
    try {
      final d = jsonDecode(utf8.decode(r.bodyBytes));
      return d is Map<String, dynamic> ? d : {};
    } catch (_) {
      return {};
    }
  }

  /// Validates the stored cookie against `/api/auth/status`. Throws [ChatNetworkException]
  /// when the server cannot be reached, so a flaky connection never looks like a sign-out.
  Future<ChatSession> checkSession() async {
    await load();
    if (_cookie == null || _cookie!.isEmpty) {
      return const ChatSession(ssoAuthenticated: false, tgAuthorized: false);
    }

    final statusResp = await _guard(
      () => _http.get(
        Uri.parse('$chatOrigin/api/auth/status'),
        headers: authHeaders({'Accept': 'application/json'}),
      ),
    );
    if (statusResp.statusCode == 403) {
      return const ChatSession(
        ssoAuthenticated: false,
        tgAuthorized: false,
        accessDenied: true,
      );
    }
    if (statusResp.statusCode != 200) {
      return const ChatSession(ssoAuthenticated: false, tgAuthorized: false);
    }
    final statusJson = _json(statusResp);
    if (statusJson.isEmpty) {
      return const ChatSession(ssoAuthenticated: false, tgAuthorized: false);
    }

    String? language;
    try {
      final langResp = await _http
          .get(
            Uri.parse('$chatOrigin/api/language'),
            headers: authHeaders({'Accept': 'application/json'}),
          )
          .timeout(const Duration(seconds: 10));
      if (langResp.statusCode == 200) {
        final lang = _json(langResp)['language']?.toString();
        if (lang == 'ru' || lang == 'en' || lang == 'de') language = lang;
      }
    } catch (_) {}

    final userMap = statusJson['user'];
    return ChatSession(
      ssoAuthenticated: true,
      tgAuthorized: statusJson['authorized'] == true,
      tgConfigured: statusJson['configured'] != false,
      email: _email,
      language: language,
      tgUser: userMap is Map<String, dynamic>
          ? TelegramUser.fromJson(userMap)
          : null,
    );
  }

  Future<SsoLoginResult> _sessionResult(String failureCode) async {
    final session = await checkSession();
    if (session.ssoAuthenticated) return SsoLoginSuccess(session);
    if (session.accessDenied) {
      await clearLocal();
      return const SsoLoginError('err_access_denied');
    }
    return SsoLoginError(failureCode);
  }

  Future<SsoLoginResult> loginSso(String email, String password) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || password.isEmpty) {
      return const SsoLoginError('err_missing_credentials');
    }
    _email = cleanEmail;
    _pending2fa = null;
    final r = await _guard(
      () => _http.post(
        Uri.parse('$accountOrigin/sso/login'),
        headers: _accountHeaders({'Content-Type': 'application/json'}),
        body: jsonEncode({'email': cleanEmail, 'password': password}),
      ),
    );
    _captureCookies(r);
    final body = _json(r);

    if (r.statusCode >= 400) {
      return SsoLoginError(
        'err_sign_in_failed',
        (body['error'] ?? '').toString(),
      );
    }
    if (body['requires2fa'] == true) {
      return _pending2fa == null
          ? const SsoLoginError('err_2fa_failed')
          : const SsoLoginNeeds2fa();
    }
    if (_cookie == null || _cookie!.isEmpty) {
      return const SsoLoginError('err_no_chat_session');
    }
    await _store.write(cookie: _cookie, email: _email);
    return _sessionResult('err_no_chat_session');
  }

  /// Second SSO step. The server answers with redirects only: `Location` carries `error=` on a
  /// wrong code, and `Set-Cookie: noemt_sso=…` on success.
  Future<SsoLoginResult> verifySso2fa(String code) async {
    final pending = _pending2fa;
    if (pending == null) return const SsoLoginError('err_2fa_expired');
    final req = http.Request('POST', Uri.parse('$accountOrigin/sso/2fa'))
      ..followRedirects = false
      ..headers.addAll(
        _accountHeaders({
          'Content-Type': 'application/x-www-form-urlencoded',
          'Cookie': '$_pending2faCookieName=$pending',
        }),
      )
      ..bodyFields = {'code': code.trim()};
    final resp = await _guard(
      () async => http.Response.fromStream(await _http.send(req)),
    );
    _captureCookies(resp);

    final loc = resp.headers['location'] ?? '';
    if (loc.contains('error=')) {
      final msg = Uri.decodeQueryComponent(
        loc.split('error=').last.split('&').first,
      );
      if (loc.contains('/sso/login')) {
        _pending2fa = null;
        return SsoLoginError('err_2fa_expired', msg);
      }
      return SsoLoginError('err_2fa_failed', msg);
    }
    if (_cookie == null || _cookie!.isEmpty) {
      return const SsoLoginError('err_2fa_failed');
    }
    _pending2fa = null;
    await _store.write(cookie: _cookie, email: _email);
    return _sessionResult('err_2fa_failed');
  }

  void cancel2fa() => _pending2fa = null;

  Future<SsoLoginResult> loginWithCookie(String rawCookie) async {
    var clean = rawCookie.trim();
    if (clean.startsWith('$_ssoCookieName=')) {
      clean = clean.substring('$_ssoCookieName='.length);
    }
    clean = clean.split(';').first.trim();
    if (clean.isEmpty) return const SsoLoginError('err_invalid_cookie');
    _cookie = clean;
    await _store.write(cookie: _cookie);
    final session = await checkSession();
    if (session.ssoAuthenticated) return SsoLoginSuccess(session);
    await clearLocal();
    return SsoLoginError(
      session.accessDenied ? 'err_access_denied' : 'err_invalid_cookie',
    );
  }

  /// Returns null on success, otherwise the server's error text (or an l10n key prefixed `err_`).
  Future<String?> sendTelegramCode(String phone) async {
    final clean = phone.trim();
    if (clean.isEmpty) return 'err_phone_required';
    final r = await _guard(
      () => _http.post(
        Uri.parse('$chatOrigin/api/auth/send-code'),
        headers: authHeaders({
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        }),
        body: jsonEncode({'phone': clean}),
      ),
    );
    if (r.statusCode >= 400) {
      final err = (_json(r)['error'] ?? '').toString();
      return err.isNotEmpty ? err : 'err_send_code';
    }
    return null;
  }

  Future<TgSignInResult> signInTelegram(
    String code, {
    String password = '',
  }) async {
    final payload = <String, dynamic>{'code': code.trim()};
    if (password.isNotEmpty) payload['password'] = password;
    final r = await _guard(
      () => _http.post(
        Uri.parse('$chatOrigin/api/auth/sign-in'),
        headers: authHeaders({
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        }),
        body: jsonEncode(payload),
      ),
    );
    final body = _json(r);

    if (body['needsPassword'] == true) return const TgSignInNeedsPassword();
    if (r.statusCode >= 400) {
      return TgSignInError('err_tg_sign_in', (body['error'] ?? '').toString());
    }
    final session = await checkSession();
    if (session.tgAuthorized) return TgSignInSuccess(session);
    return const TgSignInError('err_tg_sign_in');
  }

  /// Forgets the stored session on this device without contacting the server
  /// (used when the server already rejected the cookie).
  Future<void> clearLocal() async {
    _cookie = null;
    _email = null;
    _pending2fa = null;
    await _store.clear();
  }

  /// Signs out of noemt SSO (revokes the session on account.noemt.dev) and clears this device.
  Future<void> logoutSso() async {
    if (_cookie != null && _cookie!.isNotEmpty) {
      try {
        await _http
            .post(
              Uri.parse(kSsoLogoutUrl),
              headers: _accountHeaders({
                'Content-Type': 'application/json',
                'Cookie': '$_ssoCookieName=$_cookie',
              }),
              body: '{}',
            )
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // Clear local credentials even if the server cannot be reached.
      }
    }
    await clearLocal();
  }
}
