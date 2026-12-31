import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design/design_system.dart';
import '../localization/app_l10n.dart';
import '../providers/locale_provider.dart';

/// Sélecteur compact de langue (Auto Système + 8 langues) utilisable sur la page
/// d'authentification, dans les paramètres ou en barre d'action.
class LanguagePillSwitcher extends StatelessWidget {
  const LanguagePillSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final localeProvider = context.watch<LocaleProvider>();
    final current = localeProvider.option;
    final colors = context.colors;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => showLanguagePickerSheet(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: colors.subtleSurface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.language_rounded,
                  size: 16,
                  color: colors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  current.shortLabel,
                  style: context.text.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ouvre un sélecteur de langue propre (bottom sheet sur mobile, dialogue compact
/// centré sur desktop/tablette).
Future<void> showLanguagePickerSheet(BuildContext context) async {
  final isWide = MediaQuery.sizeOf(context).width >= 600;
  if (isWide) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: ctx.colors.cardSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: ctx.colors.border),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: const _LanguagePickerContent(asDialog: true),
        ),
      ),
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: context.colors.cardSurface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => const SafeArea(
      top: false,
      child: _LanguagePickerContent(asDialog: false),
    ),
  );
}

class _LanguagePickerContent extends StatelessWidget {
  final bool asDialog;
  const _LanguagePickerContent({required this.asDialog});

  @override
  Widget build(BuildContext context) {
    final localeProvider = context.watch<LocaleProvider>();
    final currentCode = localeProvider.languageCode;
    final followSystem = localeProvider.followSystem;
    final detectedOption =
        LocaleProvider.optionFor(LocaleProvider.detectSystemLanguage());
    final colors = context.colors;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        asDialog ? 16 : 10,
        16,
        asDialog ? 16 : 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!asDialog)
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          Row(
            children: [
              Icon(Icons.language_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.t('settings.choose_language'),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: colors.textSecondary),
                onPressed: () => Navigator.of(context).pop(),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: LocaleProvider.supportedLanguages.length + 1,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (ctx, idx) {
                if (idx == 0) {
                  final isSelected = followSystem;
                  return _LanguageTile(
                    badge: 'AUTO',
                    title: context.t('settings.language_auto'),
                    subtitle: detectedOption.nativeName,
                    isSelected: isSelected,
                    onTap: () {
                      localeProvider.setFollowSystem();
                      Navigator.of(ctx).pop();
                    },
                  );
                }

                final lang = LocaleProvider.supportedLanguages[idx - 1];
                final isSelected = !followSystem && lang.code == currentCode;
                return _LanguageTile(
                  badge: lang.shortLabel,
                  title: lang.nativeName,
                  isSelected: isSelected,
                  onTap: () {
                    localeProvider.setLanguage(lang.code);
                    Navigator.of(ctx).pop();
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  final String badge;
  final String title;
  final String? subtitle;
  final bool isSelected;
  final VoidCallback onTap;

  const _LanguageTile({
    required this.badge,
    required this.title,
    this.subtitle,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Material(
      color: isSelected
          ? colors.primary.withValues(alpha: 0.12)
          : colors.subtleSurface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? colors.primary : colors.border,
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                constraints: const BoxConstraints(minWidth: 42),
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? colors.primary : colors.cardSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? colors.primary : colors.border,
                  ),
                ),
                child: Text(
                  badge,
                  style: context.text.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isSelected
                        ? colors.onPrimary
                        : colors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: context.text.bodyMedium?.copyWith(
                        fontWeight:
                            isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: context.text.labelSmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: colors.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
