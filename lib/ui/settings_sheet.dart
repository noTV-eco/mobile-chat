import 'package:material_ui/material_ui.dart';

import '../i18n/chat_l10n.dart';
import '../models/chat_models.dart';

class ChatSettingsSheet extends StatelessWidget {
  const ChatSettingsSheet({
    super.key,
    required this.l10n,
    required this.session,
    required this.themeMode,
    required this.languageOverride,
    required this.onThemeModeChanged,
    required this.onLanguageChanged,
    required this.onLogoutTelegram,
    required this.onLogoutSso,
  });

  final ChatL10n l10n;
  final ChatSession session;
  final ThemeMode themeMode;
  final String? languageOverride;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<String?> onLanguageChanged;
  final Future<void> Function() onLogoutTelegram;
  final Future<void> Function() onLogoutSso;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  l10n.t('settings'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(l10n.t('theme'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  label: Text(l10n.t('theme_system')),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  label: Text(l10n.t('theme_light')),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  label: Text(l10n.t('theme_dark')),
                ),
              ],
              selected: {themeMode},
              onSelectionChanged: (sel) => onThemeModeChanged(sel.first),
            ),
            const SizedBox(height: 18),
            Text(l10n.t('language'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'auto', label: Text(l10n.t('lang_auto'))),
                ButtonSegment(value: 'en', label: Text(l10n.t('lang_en'))),
                ButtonSegment(value: 'de', label: Text(l10n.t('lang_de'))),
              ],
              selected: {languageOverride ?? 'auto'},
              onSelectionChanged: (sel) {
                final picked = sel.first;
                onLanguageChanged(picked == 'auto' ? null : picked);
              },
            ),
            const Divider(height: 28),
            Text(l10n.t('account'), style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  if (session.email != null && session.email!.isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: Text(session.email!),
                      subtitle: const Text('noemt.dev SSO'),
                    ),
                  if (session.tgUser != null)
                    ListTile(
                      leading: const Icon(Icons.send_rounded),
                      title: Text(session.tgUser!.displayName),
                      subtitle: Text(
                        [
                          if (session.tgUser!.username.isNotEmpty)
                            '@${session.tgUser!.username}',
                          if (session.tgUser!.phone.isNotEmpty)
                            session.tgUser!.phone,
                        ].join(' · '),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.of(context).pop();
                await onLogoutTelegram();
              },
              icon: const Icon(Icons.link_off),
              label: Text(l10n.t('telegram_logout')),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: () async {
                Navigator.of(context).pop();
                await onLogoutSso();
              },
              icon: const Icon(Icons.logout),
              label: Text(l10n.t('sign_out')),
            ),
          ],
        ),
      ),
    );
  }
}
