import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/chat_auth.dart';
import '../i18n/chat_l10n.dart';
import '../i18n/chat_errors.dart';
import '../models/chat_models.dart';
import '../theme.dart';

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
  bool _showPassword = false;
  bool _showTgPassword = false;
  String? _error;

  late final Listenable _fields = Listenable.merge([
    _emailCtrl,
    _passwordCtrl,
    _totpCtrl,
    _cookieCtrl,
    _phoneCtrl,
    _tgCodeCtrl,
    _tgPassCtrl,
  ]);

  bool get _canSubmitSso {
    if (_ssoNeeds2fa) return _totpCtrl.text.trim().isNotEmpty;
    if (_useCookie) return _cookieCtrl.text.trim().isNotEmpty;
    return _emailCtrl.text.trim().isNotEmpty && _passwordCtrl.text.isNotEmpty;
  }

  bool get _canSubmitTg {
    if (!_tgCodeSent) return _phoneCtrl.text.trim().isNotEmpty;
    if (_tgNeedsPassword && _tgPassCtrl.text.isEmpty) return false;
    return _tgCodeCtrl.text.trim().isNotEmpty;
  }

  void _succeeded(ChatSession session) {
    TextInput.finishAutofillContext();
    HapticFeedback.lightImpact();
    widget.onAuthenticated(session);
  }

  void _failed(String message) {
    HapticFeedback.mediumImpact();
    setState(() => _error = message);
  }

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
          _succeeded(session);
        case SsoLoginNeeds2fa():
          setState(() => _ssoNeeds2fa = true);
        case SsoLoginError(:final code):
          _failed(widget.l10n.t(code));
      }
    } catch (e) {
      if (mounted) _failed(describeError(e, widget.l10n));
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
        _failed(err.startsWith('err_') ? widget.l10n.t(err) : err);
      } else {
        setState(() {
          _tgCodeSent = true;
          _tgNeedsPassword = false;
        });
      }
    } catch (e) {
      if (mounted) _failed(describeError(e, widget.l10n));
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
          _succeeded(session);
        case TgSignInNeedsPassword():
          setState(() {
            _tgNeedsPassword = true;
            _error = widget.l10n.t('err_tg_password_needed');
          });
        case TgSignInError(:final code):
          _failed(widget.l10n.t(code));
      }
    } catch (e) {
      if (mounted) _failed(describeError(e, widget.l10n));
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
    final wide = MediaQuery.sizeOf(context).width >= 600;

    final form = AnimatedSize(
      duration: Motion.medium,
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Motion.medium,
        child: KeyedSubtree(
          key: ValueKey(_ssoDone),
          child: _ssoDone
              ? _buildTelegramStep(l10n, theme)
              : _buildSsoStep(l10n, theme),
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.symmetric(
              horizontal: wide ? Insets.xl : Insets.lg + 4,
              vertical: Insets.xl,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(child: form),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(
    ThemeData theme, {
    required String title,
    required String subtitle,
    required int step,
  }) {
    final muted = ChatColors.of(context).muted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.l10n
              .t('step_of')
              .replaceAll('{n}', '$step')
              .replaceAll('{total}', '2'),
          style: theme.textTheme.bodyMedium?.copyWith(color: muted),
        ),
        const SizedBox(height: Insets.sm),
        Semantics(
          header: true,
          child: Text(title, style: theme.textTheme.headlineMedium),
        ),
        const SizedBox(height: Insets.sm),
        Text(
          subtitle,
          style: theme.textTheme.bodyLarge?.copyWith(color: muted),
        ),
        const SizedBox(height: Insets.xl),
      ],
    );
  }

  /// The form fields and actions, straight on the ground (no card).
  Widget _card(ThemeData theme, List<Widget> children) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _errorBanner(ThemeData theme) {
    final scheme = theme.colorScheme;
    return AnimatedSwitcher(
      duration: Motion.fast,
      child: _error == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              key: ValueKey(_error),
              padding: const EdgeInsets.only(top: Insets.md),
              child: Semantics(
                liveRegion: true,
                child: Container(
                  padding: const EdgeInsets.all(Insets.md),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 20,
                        color: scheme.onErrorContainer,
                      ),
                      const SizedBox(width: Insets.sm),
                      Expanded(
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _submitButton({
    required String label,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return FilledButton(
      onPressed: _busy || !enabled ? null : onPressed,
      child: AnimatedSwitcher(
        duration: Motion.fast,
        child: _busy
            ? SizedBox(
                key: const ValueKey('busy'),
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: ChatColors.of(context).muted,
                ),
              )
            : Text(label, key: ValueKey(label), textAlign: TextAlign.center),
      ),
    );
  }

  Widget _passwordToggle(ChatL10n l10n, bool visible, VoidCallback onTap) {
    return IconButton(
      tooltip: l10n.t(visible ? 'hide_password' : 'show_password'),
      icon: Icon(
        visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
      onPressed: onTap,
    );
  }

  Widget _buildSsoStep(ChatL10n l10n, ThemeData theme) {
    return ListenableBuilder(
      listenable: _fields,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            theme,
            title: l10n.t('app_title'),
            subtitle: l10n.t('sso_subtitle'),
            step: 1,
          ),
          _card(theme, [
            if (_ssoNeeds2fa) ...[
              TextField(
                key: const ValueKey('totp'),
                controller: _totpCtrl,
                autofocus: true,
                enabled: !_busy,
                keyboardType: TextInputType.visiblePassword,
                autofillHints: const [AutofillHints.oneTimeCode],
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: l10n.t('totp_code'),
                  helperText: l10n.t('totp_hint'),
                  helperMaxLines: 3,
                ),
                onSubmitted: (_) => _canSubmitSso ? _submitSso() : null,
              ),
            ] else if (_useCookie) ...[
              TextField(
                key: const ValueKey('cookie'),
                controller: _cookieCtrl,
                enabled: !_busy,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: l10n.t('session_cookie'),
                  helperText: l10n.t('session_cookie_hint'),
                  helperMaxLines: 3,
                ),
                onSubmitted: (_) => _canSubmitSso ? _submitSso() : null,
              ),
            ] else ...[
              TextField(
                key: const ValueKey('email'),
                controller: _emailCtrl,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                autofillHints: const [
                  AutofillHints.email,
                  AutofillHints.username,
                ],
                decoration: InputDecoration(labelText: l10n.t('email')),
              ),
              const SizedBox(height: Insets.md),
              TextField(
                key: const ValueKey('password'),
                controller: _passwordCtrl,
                enabled: !_busy,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: l10n.t('password'),
                  suffixIcon: _passwordToggle(
                    l10n,
                    _showPassword,
                    () => setState(() => _showPassword = !_showPassword),
                  ),
                ),
                onSubmitted: (_) => _canSubmitSso ? _submitSso() : null,
              ),
            ],
            _errorBanner(theme),
            const SizedBox(height: Insets.xl),
            _submitButton(
              label: _ssoNeeds2fa ? l10n.t('verify_2fa') : l10n.t('sign_in'),
              enabled: _canSubmitSso,
              onPressed: _submitSso,
            ),
            const SizedBox(height: Insets.sm),
            if (_ssoNeeds2fa)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _ssoNeeds2fa = false;
                        _totpCtrl.clear();
                        _error = null;
                      }),
                child: Text(l10n.t('back')),
              )
            else
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _useCookie = !_useCookie;
                        _error = null;
                      }),
                child: Text(
                  _useCookie ? l10n.t('use_sso') : l10n.t('use_cookie'),
                  textAlign: TextAlign.center,
                ),
              ),
          ]),
        ],
      ),
    );
  }

  Widget _buildTelegramStep(ChatL10n l10n, ThemeData theme) {
    return ListenableBuilder(
      listenable: _fields,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(
            theme,
            title: l10n.t('tg_connect_title'),
            subtitle: l10n.t('tg_connect_subtitle'),
            step: 2,
          ),
          _card(theme, [
            if (!_tgCodeSent) ...[
              TextField(
                key: const ValueKey('phone'),
                controller: _phoneCtrl,
                enabled: !_busy,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.telephoneNumber],
                decoration: InputDecoration(labelText: l10n.t('phone_number')),
                onSubmitted: (_) => _canSubmitTg ? _sendTgCode() : null,
              ),
            ] else ...[
              TextField(
                key: const ValueKey('tg-code'),
                controller: _tgCodeCtrl,
                enabled: !_busy,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                textInputAction: _tgNeedsPassword
                    ? TextInputAction.next
                    : TextInputAction.done,
                decoration: InputDecoration(labelText: l10n.t('telegram_code')),
                onSubmitted: (_) => !_tgNeedsPassword && _canSubmitTg
                    ? _submitTgSignIn()
                    : null,
              ),
              if (_tgNeedsPassword) ...[
                const SizedBox(height: Insets.md),
                TextField(
                  key: const ValueKey('tg-password'),
                  controller: _tgPassCtrl,
                  enabled: !_busy,
                  autofocus: true,
                  obscureText: !_showTgPassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: l10n.t('tg_2fa_password'),
                    suffixIcon: _passwordToggle(
                      l10n,
                      _showTgPassword,
                      () => setState(() => _showTgPassword = !_showTgPassword),
                    ),
                  ),
                  onSubmitted: (_) => _canSubmitTg ? _submitTgSignIn() : null,
                ),
              ],
            ],
            _errorBanner(theme),
            const SizedBox(height: Insets.xl),
            _submitButton(
              label: _tgCodeSent
                  ? l10n.t('sign_in_telegram')
                  : l10n.t('send_login_code'),
              enabled: _canSubmitTg,
              onPressed: _tgCodeSent ? _submitTgSignIn : _sendTgCode,
            ),
            const SizedBox(height: Insets.sm),
            if (_tgCodeSent)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _tgCodeSent = false;
                        _tgNeedsPassword = false;
                        _tgCodeCtrl.clear();
                        _error = null;
                      }),
                child: Text(l10n.t('change_phone')),
              ),
            TextButton(
              onPressed: _busy ? null : _signOutSso,
              child: Text(l10n.t('sign_out_sso')),
            ),
          ]),
        ],
      ),
    );
  }
}
