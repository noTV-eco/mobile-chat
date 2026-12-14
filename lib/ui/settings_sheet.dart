import 'package:material_ui/material_ui.dart';
import 'package:noemt_m3e/noemt_m3e.dart';

import '../i18n/chat_l10n.dart';
import '../models/chat_models.dart';
import '../theme.dart';
import 'widgets/chat_avatar.dart';
import 'widgets/sheet_actions.dart';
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
    final scheme = theme.colorScheme;
    final tg = session.tgUser;
    final name = tg != null && tg.displayName.isNotEmpty
        ? tg.displayName
        : (session.email ?? l10n.t('account'));
    final handle = [
      if (tg != null && tg.username.isNotEmpty) '@${tg.username}',
      if (session.email != null && session.email!.isNotEmpty) session.email!,
    ].join(', ');

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ChatAvatar(
                  title: name,
                  seed: session.email ?? name,
                  radius: 26,
                ),
                const SizedBox(width: Insets.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                      if (handle.isNotEmpty)
                        Text(
                          handle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.t('close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            SectionHeading(
              l10n.t('theme'),
              padding: const EdgeInsets.fromLTRB(
                Insets.xs,
                Insets.xl,
                Insets.xs,
                Insets.sm,
              ),
            ),
            SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  label: _SegmentLabel(l10n.t('theme_system')),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  label: _SegmentLabel(l10n.t('theme_light')),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  label: _SegmentLabel(l10n.t('theme_dark')),
                ),
              ],
              // Live from the account theme, so the choice shows at once (and changes made elsewhere too).
              selected: {AccountThemeScope.maybeOf(context)?.themeMode ?? themeMode},
              onSelectionChanged: (sel) => onThemeModeChanged(sel.first),
            ),
            const SizedBox(height: Insets.sm),
            const AppearanceTile(),
            SectionHeading(
              l10n.t('language'),
              padding: const EdgeInsets.fromLTRB(
                Insets.xs,
                Insets.xl,
                Insets.xs,
                Insets.sm,
              ),
            ),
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
                ButtonSegment(
                  value: 'ru',
                  label: _SegmentLabel(l10n.t('lang_ru')),
                ),
              ],
              selected: {languageOverride ?? 'auto'},
              onSelectionChanged: (sel) {
                final picked = sel.first;
                onLanguageChanged(picked == 'auto' ? null : picked);
              },
            ),
            if ((session.email != null && session.email!.isNotEmpty) ||
                tg != null) ...[
              SectionHeading(
                l10n.t('account'),
                padding: const EdgeInsets.fromLTRB(
                  Insets.xs,
                  Insets.xl,
                  Insets.xs,
                  Insets.sm,
                ),
              ),
              SheetActionGroup(
                children: [
                  if (session.email != null && session.email!.isNotEmpty)
                    _InfoRow(
                      icon: Icons.badge_outlined,
                      title: session.email!,
                      subtitle: l10n.t('noemt_account'),
                    ),
                  if (tg != null)
                    _InfoRow(
                      icon: Icons.send_rounded,
                      title: tg.displayName,
                      subtitle: [
                        if (tg.username.isNotEmpty) '@${tg.username}',
                        if (tg.phone.isNotEmpty) tg.phone,
                      ].join(', '),
                    ),
                ],
              ),
            ],
            const SizedBox(height: Insets.xl),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  icon: Icons.link_off_rounded,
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
              icon: const Icon(Icons.link_off_rounded),
              label: Text(l10n.t('telegram_logout')),
            ),
            const SizedBox(height: Insets.sm + 2),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.error,
                side: BorderSide(color: scheme.error.withValues(alpha: 0.5)),
              ),
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  icon: Icons.logout_rounded,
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
              icon: const Icon(Icons.logout_rounded),
              label: Text(l10n.t('sign_out')),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.xs,
        vertical: Insets.sm,
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: ChatColors.of(context).muted),
          const SizedBox(width: Insets.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge,
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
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
