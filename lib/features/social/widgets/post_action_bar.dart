import 'package:material_ui/material_ui.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/theme/ngenou_theme_ext.dart';

/// Barre d'actions d'une publication avec zones de tap confortables (>= 40 px)
/// et transitions animées pour "Utile" et "Enregistrer".
class PostActionBar extends StatelessWidget {
  final int reactionsCount;
  final int commentsCount;
  final bool isUsefulActive;
  final bool isSaved;
  final bool showReshare;
  final VoidCallback onToggleUseful;
  final VoidCallback onOpenComments;
  final VoidCallback onAskAi;
  final VoidCallback? onReshare;
  final VoidCallback onToggleSave;

  const PostActionBar({
    super.key,
    required this.reactionsCount,
    required this.commentsCount,
    required this.isUsefulActive,
    required this.isSaved,
    required this.showReshare,
    required this.onToggleUseful,
    required this.onOpenComments,
    required this.onAskAi,
    this.onReshare,
    required this.onToggleSave,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final tokens = context.ngenouTokens;

    return Row(
      children: [
        _AnimatedActionPill(
          icon: isUsefulActive
              ? Icons.lightbulb_rounded
              : Icons.lightbulb_outline_rounded,
          label: context.t('social_posts.action_useful_count', {
            'count': '$reactionsCount',
          }),
          active: isUsefulActive,
          activeColor: scheme.primary,
          isDark: isDark,
          onTap: onToggleUseful,
        ),
        const SizedBox(width: 8),
        _AnimatedActionPill(
          icon: Icons.chat_bubble_outline_rounded,
          label: '$commentsCount',
          active: false,
          activeColor: scheme.primary,
          isDark: isDark,
          onTap: onOpenComments,
        ),
        const SizedBox(width: 8),
        _AnimatedActionPill(
          icon: Icons.psychology_outlined,
          label: context.t('social_posts.action_ai_label'),
          active: false,
          activeColor: scheme.primary,
          isDark: isDark,
          onTap: onAskAi,
        ),
        if (showReshare && onReshare != null) ...[
          const SizedBox(width: 6),
          SizedBox(
            width: 40,
            height: 40,
            child: IconButton(
              tooltip: context.t('social_posts.action_reshare_tooltip'),
              padding: EdgeInsets.zero,
              onPressed: onReshare,
              icon: Icon(
                Icons.repeat_rounded,
                size: 19,
                color: tokens.mutedText,
              ),
            ),
          ),
        ],
        const Spacer(),
        SizedBox(
          width: 42,
          height: 42,
          child: IconButton(
            tooltip: isSaved
                ? context.t('social_posts.action_unsave_tooltip')
                : context.t('social_posts.action_save_offline_tooltip'),
            padding: EdgeInsets.zero,
            onPressed: onToggleSave,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                isSaved
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_outline_rounded,
                key: ValueKey<bool>(isSaved),
                size: 21,
                color: isSaved ? scheme.primary : tokens.mutedText,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AnimatedActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color activeColor;
  final bool isDark;
  final VoidCallback onTap;

  const _AnimatedActionPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.ngenouTokens;
    final bg = active
        ? activeColor.withValues(alpha: isDark ? 0.22 : 0.14)
        : tokens.subtleSurface;
    final fg = active ? activeColor : tokens.mutedText;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(tokens.chipRadius),
        mouseCursor: SystemMouseCursors.click,
        hoverColor: activeColor.withValues(alpha: 0.10),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(tokens.chipRadius),
            border: Border.all(
              color: active
                  ? activeColor.withValues(alpha: 0.35)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: active ? 1.08 : 1.0,
                duration: const Duration(milliseconds: 160),
                child: Icon(icon, size: 17, color: fg),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
