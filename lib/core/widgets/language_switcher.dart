import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../design/design_system.dart';
import '../providers/locale_provider.dart';

/// Sélecteur compact de langue (FR / EN) utilisable sur la page d'authentification
/// ou en barre d'action.
class LanguagePillSwitcher extends StatelessWidget {
  const LanguagePillSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final localeProvider = context.watch<LocaleProvider>();
    final isEn = localeProvider.isEnglish;
    final colors = context.colors;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.subtleSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LangPillOption(
            label: 'FR',
            selected: !isEn,
            onTap: () => localeProvider.setLanguage('fr'),
          ),
          _LangPillOption(
            label: 'EN',
            selected: isEn,
            onTap: () => localeProvider.setLanguage('en'),
          ),
        ],
      ),
    );
  }
}

class _LangPillOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _LangPillOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? colors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: context.text.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: selected ? colors.onPrimary : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
