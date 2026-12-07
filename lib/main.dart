import 'package:material_ui/material_ui.dart';

import 'i18n/chat_errors.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'api/chat_api.dart';
import 'auth/chat_auth.dart';
import 'crypto/chat_e2ee.dart';
import 'i18n/chat_l10n.dart';
import 'models/chat_models.dart';
import 'services/chat_notifications.dart';
import 'theme.dart';
import 'ui/chat_home_screen.dart';
import 'ui/login_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  static const _prefTheme = 'noemt_chat_theme';
  static const _prefLang = 'noemt_chat_lang';

  late final ChatAuthClient _auth = widget.auth ?? ChatAuthClient();
  late final ChatApi _api = ChatApi(auth: _auth);
  late final ChatE2eeService _e2ee = widget.e2ee ?? ChatE2eeService();

  ChatSession? _session;
  bool _checking = true;
  Object? _startupError;
  ThemeMode _themeMode = ThemeMode.system;
  String? _languageOverride;

  @override
  void initState() {
    super.initState();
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
      final savedTheme = prefs.getString(_prefTheme);
      final savedLang = prefs.getString(_prefLang);
      if (mounted) {
        setState(() {
          _themeMode = switch (savedTheme) {
            'light' => ThemeMode.light,
            'dark' => ThemeMode.dark,
            _ => ThemeMode.system,
          };
          _languageOverride = (savedLang == 'en' || savedLang == 'de')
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

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefTheme, switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      });
    } catch (_) {}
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

    return MaterialApp(
      title: l10n.t('app_title'),
      locale: l10n.locale,
      supportedLocales: const [Locale('en'), Locale('de')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: NoemtChatTheme.light(),
      darkTheme: NoemtChatTheme.dark(),
      themeMode: _themeMode,
      home: _checking
          ? const Scaffold(body: Center(child: CircularProgressIndicator()))
          : _startupError != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(describeError(_startupError!, l10n)),
                      TextButton(
                        onPressed: _bootstrap,
                        child: Text(l10n.t('retry')),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : (!ready
                ? ChatLoginScreen(
                    auth: _auth,
                    l10n: l10n,
                    initialSession: _session,
                    onAuthenticated: (s) => setState(() => _session = s),
                  )
                : ChatHomeScreen(
                    api: _api,
                    auth: _auth,
                    e2ee: _e2ee,
                    session: _session!,
                    l10n: l10n,
                    themeMode: _themeMode,
                    languageOverride: _languageOverride,
                    onThemeModeChanged: _setThemeMode,
                    onLanguageChanged: _setLanguageOverride,
                    onSessionChanged: (s) => setState(() => _session = s),
                    enableLiveSocket: widget.enableLiveSocket,
                  )),
    );
  }
}
