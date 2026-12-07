import 'package:material_ui/material_ui.dart';

import '../auth/chat_auth.dart';
import '../i18n/chat_l10n.dart';
import '../i18n/chat_errors.dart';
import '../models/chat_models.dart';

/// Two-stage login screen:
/// 1) Noemt Account SSO (`account.noemt.dev` + 2FA or session cookie).
/// 2) Telegram phone / code / 2FA cloud password (`/api/auth/*`) when SSO is signed in
///    but the server's Telegram MTProto session is not yet authorized.
class ChatLoginScreen extends StatefulWidget {
  const ChatLoginScreen({
    super.key,
    required this.auth,
    required this.l10n,
    required this.onAuthenticated,
    this.initialSession,
  });

  final ChatAuthClient auth;
  final ChatL10n l10n;
  final ChatSession? initialSession;
  final void Function(ChatSession session) onAuthenticated;

  @override
  State<ChatLoginScreen> createState() => _ChatLoginScreenState();
}

class _ChatLoginScreenState extends State<ChatLoginScreen> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _totpCtrl = TextEditingController();
  final _cookieCtrl = TextEditingController();

  final _phoneCtrl = TextEditingController();
  final _tgCodeCtrl = TextEditingController();
  final _tgPassCtrl = TextEditingController();

  late bool _ssoDone = widget.initialSession?.ssoAuthenticated == true;
  bool _ssoNeeds2fa = false;
  bool _useCookie = false;

  bool _tgCodeSent = false;
  bool _tgNeedsPassword = false;

  bool _busy = false;
  String? _error;

  @override
  void didUpdateWidget(covariant ChatLoginScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSession?.ssoAuthenticated == true && !_ssoDone) {
      _ssoDone = true;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _totpCtrl.dispose();
    _cookieCtrl.dispose();
    _phoneCtrl.dispose();
    _tgCodeCtrl.dispose();
    _tgPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitSso() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final SsoLoginResult res;
      if (_ssoNeeds2fa) {
        res = await widget.auth.verifySso2fa(_totpCtrl.text);
      } else if (_useCookie) {
        res = await widget.auth.loginWithCookie(_cookieCtrl.text);
      } else {
        res = await widget.auth.loginSso(_emailCtrl.text, _passwordCtrl.text);
      }
      if (!mounted) return;
      switch (res) {
        case SsoLoginSuccess(:final session):
          widget.onAuthenticated(session);
        case SsoLoginNeeds2fa():
          setState(() => _ssoNeeds2fa = true);
        case SsoLoginError(:final code):
          setState(() => _error = widget.l10n.t(code));
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e, widget.l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendTgCode() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final err = await widget.auth.sendTelegramCode(_phoneCtrl.text);
      if (!mounted) return;
      if (err != null) {
        setState(
          () => _error = err.startsWith('err_') ? widget.l10n.t(err) : err,
        );
      } else {
        setState(() {
          _tgCodeSent = true;
          _tgNeedsPassword = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e, widget.l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitTgSignIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await widget.auth.signInTelegram(
        _tgCodeCtrl.text,
        password: _tgPassCtrl.text,
      );
      if (!mounted) return;
      switch (res) {
        case TgSignInSuccess(:final session):
          widget.onAuthenticated(session);
        case TgSignInNeedsPassword():
          setState(() {
            _tgNeedsPassword = true;
            _error = widget.l10n.t('err_tg_password_needed');
          });
        case TgSignInError(:final code):
          setState(() => _error = widget.l10n.t(code));
      }
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e, widget.l10n));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutSso() async {
    await widget.auth.logoutSso();
    if (!mounted) return;
    setState(() {
      _ssoDone = false;
      _ssoNeeds2fa = false;
      _tgCodeSent = false;
      _tgNeedsPassword = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _ssoDone
                      ? _buildTelegramStep(l10n, theme)
                      : _buildSsoStep(l10n, theme),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSsoStep(ChatL10n l10n, ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.forum_rounded,
              color: theme.colorScheme.primary,
              size: 28,
            ),
            const SizedBox(width: 10),
            Text(
              l10n.t('app_title'),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(l10n.t('sso_subtitle'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),
        if (_ssoNeeds2fa) ...[
          TextField(
            controller: _totpCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.t('totp_code')),
            onSubmitted: (_) => _submitSso(),
          ),
        ] else if (_useCookie) ...[
          TextField(
            controller: _cookieCtrl,
            decoration: InputDecoration(labelText: l10n.t('session_cookie')),
            onSubmitted: (_) => _submitSso(),
          ),
        ] else ...[
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(labelText: l10n.t('email')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordCtrl,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(labelText: l10n.t('password')),
            onSubmitted: (_) => _submitSso(),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy ? null : _submitSso,
          child: _busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_ssoNeeds2fa ? l10n.t('verify_2fa') : l10n.t('sign_in')),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _useCookie = !_useCookie;
                  _ssoNeeds2fa = false;
                  _error = null;
                }),
          child: Text(_useCookie ? l10n.t('use_sso') : l10n.t('use_cookie')),
        ),
      ],
    );
  }

  Widget _buildTelegramStep(ChatL10n l10n, ThemeData theme) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              Icons.send_rounded,
              color: theme.colorScheme.primary,
              size: 26,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.t('tg_connect_title'),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(l10n.t('tg_connect_subtitle'), style: theme.textTheme.bodySmall),
        const SizedBox(height: 20),
        if (!_tgCodeSent) ...[
          TextField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: l10n.t('phone_number')),
            onSubmitted: (_) => _sendTgCode(),
          ),
        ] else ...[
          TextField(
            controller: _tgCodeCtrl,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: l10n.t('telegram_code')),
            onSubmitted: (_) => _submitTgSignIn(),
          ),
          if (_tgNeedsPassword) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _tgPassCtrl,
              obscureText: true,
              decoration: InputDecoration(labelText: l10n.t('tg_2fa_password')),
              onSubmitted: (_) => _submitTgSignIn(),
            ),
          ],
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _busy
              ? null
              : (_tgCodeSent ? _submitTgSignIn : _sendTgCode),
          child: _busy
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(
                  _tgCodeSent
                      ? l10n.t('sign_in_telegram')
                      : l10n.t('send_login_code'),
                ),
        ),
        if (_tgCodeSent) ...[
          const SizedBox(height: 6),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _tgCodeSent = false;
                    _tgNeedsPassword = false;
                    _error = null;
                  }),
            child: Text(l10n.t('change_phone')),
          ),
        ],
        TextButton(
          onPressed: _busy ? null : _signOutSso,
          child: Text(l10n.t('sign_out_sso')),
        ),
      ],
    );
  }
}
