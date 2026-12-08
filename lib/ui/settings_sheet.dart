import 'package:material_ui/material_ui.dart';

import '../i18n/chat_l10n.dart';
import '../models/chat_models.dart';
import '../theme.dart';
import 'widgets/state_views.dart';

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
        padding: const EdgeInsets.fromLTRB(Insets.xl, 0, Insets.xl, Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.t('settings'),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.t('close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: Insets.md),
            _SectionLabel(l10n.t('theme')),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_outlined),
                  label: _SegmentLabel(l10n.t('theme_system')),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined),
                  label: _SegmentLabel(l10n.t('theme_light')),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined),
                  label: _SegmentLabel(l10n.t('theme_dark')),
                ),
              ],
              selected: {themeMode},
              onSelectionChanged: (sel) => onThemeModeChanged(sel.first),
            ),
            const SizedBox(height: Insets.xl),
            _SectionLabel(l10n.t('language')),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'auto',
                  label: _SegmentLabel(l10n.t('lang_auto')),
                ),
                ButtonSegment(
                  value: 'en',
                  label: _SegmentLabel(l10n.t('lang_en')),
                ),
                ButtonSegment(
                  value: 'de',
                  label: _SegmentLabel(l10n.t('lang_de')),
                ),
              ],
              selected: {languageOverride ?? 'auto'},
              onSelectionChanged: (sel) {
                final picked = sel.first;
                onLanguageChanged(picked == 'auto' ? null : picked);
              },
            ),
            const SizedBox(height: Insets.xl),
            _SectionLabel(l10n.t('account')),
            Card(
              child: Column(
                children: [
                  if (session.email != null && session.email!.isNotEmpty)
                    ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: Text(
                        session.email!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(l10n.t('noemt_account')),
                    ),
                  if (session.tgUser != null)
                    ListTile(
                      leading: const Icon(Icons.send_rounded),
                      title: Text(
                        session.tgUser!.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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
            const SizedBox(height: Insets.lg),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  icon: Icons.link_off,
                  title: l10n.t('telegram_logout'),
                  message: l10n.t('telegram_logout_confirm'),
                  confirmLabel: l10n.t('disconnect'),
                  cancelLabel: l10n.t('cancel'),
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
                Navigator.of(context).pop();
                await onLogoutTelegram();
              },
              icon: const Icon(Icons.link_off),
              label: Text(l10n.t('telegram_logout')),
            ),
            const SizedBox(height: Insets.sm),
            FilledButton.tonalIcon(
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  icon: Icons.logout,
                  title: l10n.t('sign_out'),
                  message: l10n.t('sign_out_confirm'),
                  confirmLabel: l10n.t('sign_out'),
                  cancelLabel: l10n.t('cancel'),
                  destructive: true,
                );
                if (!ok || !context.mounted) return;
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Insets.sm),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Segment label that shrinks instead of overflowing on narrow screens or
/// large text sizes.
class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis);
  }
}
