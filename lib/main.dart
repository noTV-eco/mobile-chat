import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'i18n/chat_errors.dart';

import 'api/chat_api.dart';
import 'auth/chat_auth.dart';
import 'crypto/chat_e2ee.dart';
import 'i18n/chat_l10n.dart';
import 'models/chat_models.dart';
import 'services/chat_notifications.dart';
import 'theme.dart';
import 'ui/chat_home_screen.dart';
import 'ui/login_screen.dart';
import 'ui/widgets/state_views.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars; screens use SafeArea.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  await ChatNotifications.instance.init();
  runApp(const NoemtChatApp());
}

class NoemtChatApp extends StatefulWidget {
  const NoemtChatApp({
    super.key,
    this.auth,
    this.e2ee,
    this.enableLiveSocket = true,
  });

  final ChatAuthClient? auth;
  final ChatE2eeService? e2ee;
  final bool enableLiveSocket;

  @override
  State<NoemtChatApp> createState() => _NoemtChatAppState();
}

class _NoemtChatAppState extends State<NoemtChatApp> {
  static const _prefLang = 'noemt_chat_lang';

  late final ChatAuthClient _auth = widget.auth ?? ChatAuthClient();
  late final ChatApi _api = ChatApi(auth: _auth);
  late final ChatE2eeService _e2ee = widget.e2ee ?? ChatE2eeService();

  ChatSession? _session;
  bool _checking = true;
  Object? _startupError;
  late final AccountThemeController _theme = AccountThemeController(
    headers: () => ssoCookieHeaders(_auth.cookie),
    fallbackSeed: NoemtChatTheme.accentSeed,
    onSignedOut: _bootstrap,
  );
  String? _languageOverride;

  @override
  void initState() {
    super.initState();
    _theme.start();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    if (mounted) {
      setState(() {
        _checking = true;
        _startupError = null;
      });
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedLang = prefs.getString(_prefLang);
      if (mounted) {
        setState(() {
          _languageOverride = (savedLang == 'ru' || savedLang == 'en' || savedLang == 'de')
              ? savedLang
              : null;
        });
      }
    } catch (_) {}

    try {
      final session = await _auth.checkSession();
      if (mounted) {
        setState(() {
          _session = session.ssoAuthenticated ? session : null;
          _checking = false;
        });
        _syncTheme();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _checking = false;
          _startupError = e;
        });
      }
    }
  }

  /// Light/dark is part of the account theme: changing it here changes it on every device.
  Future<void> _setThemeMode(ThemeMode mode) async {
    await _theme.update(
      _theme.effective.copyWith(
        mode: switch (mode) {
          ThemeMode.light => 'light',
          ThemeMode.dark => 'dark',
          ThemeMode.system => 'auto',
        },
      ),
    );
  }

  void _syncTheme() => _session == null ? _theme.disconnect() : _theme.connect();

  void _setSession(ChatSession? s) {
    setState(() => _session = s);
    _syncTheme();
  }

  @override
  void dispose() {
    _theme.dispose();
    super.dispose();
  }

  Future<void> _setLanguageOverride(String? lang) async {
    setState(() => _languageOverride = lang);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (lang == null) {
        await prefs.remove(_prefLang);
      } else {
        await prefs.setString(_prefLang, lang);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final l10n = ChatL10n.resolve(
      accountLang: _languageOverride ?? _session?.language,
    );

    final ready =
        _session != null &&
        _session!.ssoAuthenticated &&
        _session!.tgAuthorized;

    final Widget home;
    final String stage;
    if (_checking) {
      stage = 'splash';
      home = _SplashScreen(
        label: l10n.t('loading'),
        title: l10n.t('app_title'),
      );
    } else if (_startupError != null) {
      stage = 'error';
      home = Scaffold(
        body: SafeArea(
          child: StateMessage(
            icon: Icons.cloud_off_rounded,
            title: l10n.t('startup_failed'),
            message: describeError(_startupError!, l10n),
            actionLabel: l10n.t('retry'),
            onAction: _bootstrap,
            isError: true,
          ),
        ),
      );
    } else if (!ready) {
      stage = 'login';
      home = ChatLoginScreen(
        auth: _auth,
        l10n: l10n,
        initialSession: _session,
        onAuthenticated: _setSession,
      );
    } else {
      stage = 'home';
      home = ChatHomeScreen(
        api: _api,
        auth: _auth,
        e2ee: _e2ee,
        session: _session!,
        l10n: l10n,
        themeMode: _theme.themeMode,
        languageOverride: _languageOverride,
        onThemeModeChanged: _setThemeMode,
        onLanguageChanged: _setLanguageOverride,
        onSessionChanged: _setSession,
        enableLiveSocket: widget.enableLiveSocket,
      );
    }

    return AccountThemeBuilder(
      controller: _theme,
      builder: (context, _, _, mode) => MaterialApp(
      title: l10n.t('app_title'),
      debugShowCheckedModeBanner: false,
      locale: l10n.locale,
      supportedLocales: const [Locale('en'), Locale('de'), Locale('ru')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: NoemtChatTheme.light(_theme.effective),
      darkTheme: NoemtChatTheme.dark(_theme.effective),
      themeMode: mode,
      builder: (context, child) {
        final brightness = switch (mode) {
          ThemeMode.light => Brightness.light,
          ThemeMode.dark => Brightness.dark,
          ThemeMode.system => MediaQuery.platformBrightnessOf(context),
        };
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: NoemtChatTheme.overlayStyle(brightness),
          child: M3eScale.wrap(context, child),
        );
      },
      home: AnimatedSwitcher(
        duration: Motion.medium,
        switchInCurve: Motion.curve,
        switchOutCurve: Curves.easeIn,
        child: KeyedSubtree(key: ValueKey(stage), child: home),
      ),
      ),
    );
  }
}

/// Shown while the stored session is checked: the app name and a thin
/// progress line, on the same ground as the launch screen.
class _SplashScreen extends StatelessWidget {
  const _SplashScreen({required this.label, required this.title});

  final String label;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Semantics(
          label: label,
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Text(title, style: theme.textTheme.headlineMedium),
              ),
              const SizedBox(height: Insets.lg),
              const SizedBox(width: 120, child: LinearProgressIndicator()),
            ],
          ),
        ),
      ),
    );
  }
}
