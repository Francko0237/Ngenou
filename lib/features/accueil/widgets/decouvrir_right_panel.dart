import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/providers/theme_provider.dart';
import '../../../core/theme/ngenou_theme_ext.dart';
import '../../social/widgets/post_card.dart';

/// Panneau latéral droit collant (sticky) sur desktop >= 1280 px :
/// 1. Carte Ngenou IA
/// 2. Carte Préférences du fil (Mode Focus, Économie de data)
/// 3. Carte Accès rapide (Cours, Quotidien)
class DecouvrirRightPanel extends StatelessWidget {
  final bool dataSaver;
  final ValueChanged<bool> onToggleDataSaver;
  final VoidCallback onOpenAi;
  final VoidCallback onExploreCourses;
  final VoidCallback onOpenQuotidien;
  final GlobalKey? aiCardKey;

  const DecouvrirRightPanel({
    super.key,
    required this.dataSaver,
    required this.onToggleDataSaver,
    required this.onOpenAi,
    required this.onExploreCourses,
    required this.onOpenQuotidien,
    this.aiCardKey,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    final themeProvider = context.watch<ThemeProvider>();

    return SizedBox(
      width: 316,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(0, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── 1. Carte Ngenou IA ───────────────────────────────────────────
            PostCard(
              key: aiCardKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Image.asset(
                        'assets/images/launcher_icon.png',
                        height: 28,
                        width: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.t('common.ai_label'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.t('discover.ai_card_desc'),
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: tokens.mutedText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onOpenAi,
                      style: FilledButton.styleFrom(
                        backgroundColor: scheme.primary,
                        foregroundColor: scheme.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.psychology_rounded, size: 18),
                      label: Text(context.t('discover.open_ai_tutor')),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── 2. Carte Préférences du fil ──────────────────────────────────
            PostCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('discover.feed_prefs'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _SwitchRow(
                    icon: Icons.center_focus_strong_rounded,
                    label: context.t('settings.focus_mode'),
                    value: themeProvider.isFocusMode,
                    onChanged: (v) => themeProvider.toggleFocusMode(v),
                  ),
                  const SizedBox(height: 8),
                  _SwitchRow(
                    icon: Icons.data_saver_on_rounded,
                    iconColor: context.colors.success,
                    label: context.t('discover.eco_mode'),
                    value: dataSaver,
                    onChanged: onToggleDataSaver,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── 3. Carte Accès rapide ────────────────────────────────────────
            PostCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('discover.quick_access'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _QuickShortcutTile(
                    icon: Icons.auto_stories_rounded,
                    title: context.t('discover.my_courses'),
                    subtitle: context.t('discover.my_courses_sub'),
                    onTap: onExploreCourses,
                  ),
                  const SizedBox(height: 6),
                  _QuickShortcutTile(
                    icon: Icons.calendar_month_rounded,
                    title: context.t('nav.daily'),
                    subtitle: context.t('discover.daily_sub'),
                    onTap: onOpenQuotidien,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.icon,
    this.iconColor,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor ?? scheme.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.mutedText,
            ),
          ),
        ),
        Switch(
          value: value,
          activeThumbColor: scheme.onPrimary,
          activeTrackColor: scheme.primary,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _QuickShortcutTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickShortcutTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        mouseCursor: SystemMouseCursors.click,
        hoverColor: scheme.primary.withValues(alpha: 0.08),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: scheme.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: tokens.mutedText),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: tokens.mutedText,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
