import 'package:material_ui/material_ui.dart';

import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_popup_menu.dart';
import '../../../core/widgets/course_cover_art.dart';
import '../../course_builder/manage_custom_course_page.dart';

class MatiereCard extends StatelessWidget {
  final String titre;
  final IconData icon;
  final bool isAvailable;
  final double progression;
  final VoidCallback onTap;
  final bool isCustom;
  final bool isPublic;
  final String? matiereId;
  final String? coverImageUrl;
  final Color? couleur;
  final VoidCallback? onMoveToFolder;
  final VoidCallback? onRemoveFromFolder;
  final VoidCallback? onManageCourse;
  final VoidCallback? onShareCourse;
  final VoidCallback? onDeleteCourse;
  final bool disableLongPress;

  const MatiereCard({
    super.key,
    required this.titre,
    required this.icon,
    required this.isAvailable,
    required this.progression,
    required this.onTap,
    this.isCustom = false,
    this.isPublic = false,
    this.matiereId,
    this.coverImageUrl,
    this.couleur,
    this.onMoveToFolder,
    this.onRemoveFromFolder,
    this.onManageCourse,
    this.onShareCourse,
    this.onDeleteCourse,
    this.disableLongPress = false,
  });

  bool get _hasMenu =>
      onMoveToFolder != null ||
      onRemoveFromFolder != null ||
      onManageCourse != null ||
      onShareCourse != null ||
      onDeleteCourse != null;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardCouleur = couleur ?? c.primary;
    final hasCover = CourseCoverArt.hasValidCoverUrl(coverImageUrl);
    final clampedProgress = progression.clamp(0.0, 100.0);
    final isCompleted = clampedProgress >= 100;

    return Opacity(
      opacity: isAvailable ? 1.0 : 0.62,
      child: GestureDetector(
        onLongPress: !disableLongPress && isCustom && matiereId != null
            ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ManageCustomCoursePage(matiereId: matiereId!),
                  ),
                )
            : null,
        child: AppCard(
          padding: EdgeInsets.zero,
          onTap: isAvailable ? onTap : null,
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─── Visuel haut : photo ou couverture auto élégante ───
                  Expanded(
                    flex: 56,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(AppRadius.card - 1),
                      ),
                      child: CourseCoverArt(
                        titre: titre,
                        coverImageUrl: coverImageUrl,
                        accentColor: cardCouleur,
                        icon: icon,
                        iconMedallionSize: 50,
                        showTopScrim: hasCover,
                      ),
                    ),
                  ),

                  // ─── Contenu bas : titre + progression alignée ───
                  Expanded(
                    flex: 44,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titre,
                            style: context.text.titleSmall?.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.22,
                              letterSpacing: -0.15,
                              color: c.textPrimary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const Spacer(),
                          if (isAvailable && clampedProgress > 0) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    context.t('social_posts.matiere_progress'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.bodySmall?.copyWith(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (isCompleted) ...[
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 12.5,
                                    color: c.success,
                                  ),
                                  const SizedBox(width: 3),
                                ],
                                Text(
                                  '${clampedProgress.toStringAsFixed(0)}%',
                                  style: context.text.labelSmall?.copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isCompleted ? c.success : cardCouleur,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: clampedProgress / 100,
                                backgroundColor: c.subtleSurface,
                                valueColor: AlwaysStoppedAnimation(
                                  isCompleted ? c.success : cardCouleur,
                                ),
                                minHeight: 5,
                              ),
                            ),
                          ] else if (isAvailable) ...[
                            Row(
                              children: [
                                Text(
                                  context.t('social_posts.matiere_start'),
                                  style: context.text.labelSmall?.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: cardCouleur,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 13,
                                  color: cardCouleur,
                                ),
                              ],
                            ),
                          ] else ...[
                            Text(
                              context.t('social_posts.matiere_coming_soon'),
                              style: context.text.bodySmall?.copyWith(
                                fontSize: 11,
                                color: c.textDisabled,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Badge discret pour cours personnalisé / public
              if (isCustom)
                Positioned(
                  top: 8,
                  left: _hasMenu ? 8 : null,
                  right: _hasMenu ? null : 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3.5,
                    ),
                    decoration: BoxDecoration(
                      color: hasCover
                          ? Colors.black.withValues(alpha: 0.56)
                          : (isPublic
                              ? c.info.withValues(alpha: isDark ? 0.28 : 0.14)
                              : c.elevatedSurface.withValues(alpha: 0.90)),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      border: hasCover
                          ? Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                              width: 0.8,
                            )
                          : Border.all(
                              color: isPublic
                                  ? c.info.withValues(alpha: 0.35)
                                  : c.border,
                              width: 0.8,
                            ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPublic ? Icons.public_rounded : Icons.person_rounded,
                          size: 11,
                          color: hasCover
                              ? Colors.white
                              : (isPublic ? c.info : c.textPrimary),
                        ),
                        const SizedBox(width: 3.5),
                        Text(
                          isPublic
                              ? context.t('social_posts.matiere_badge_public')
                              : context.t('social_posts.matiere_badge_custom'),
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: hasCover
                                ? Colors.white
                                : (isPublic ? c.info : c.textPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Menu contextuel discret (ranger, gérer, partager, supprimer)
              if (_hasMenu)
                Positioned(
                  top: 7,
                  right: 7,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    splashRadius: 16,
                    onSelected: (value) {
                      if (value == 'move') onMoveToFolder?.call();
                      if (value == 'remove_folder') onRemoveFromFolder?.call();
                      if (value == 'manage') onManageCourse?.call();
                      if (value == 'share') onShareCourse?.call();
                      if (value == 'delete') onDeleteCourse?.call();
                    },
                    itemBuilder: (menuCtx) {
                      final items = <PopupMenuEntry<String>>[];
                      if (onMoveToFolder != null) {
                        items.add(
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'move',
                            icon: Icons.drive_file_move_outlined,
                            label: menuCtx.tRead('courses.move_to_folder'),
                          ),
                        );
                      }
                      if (onRemoveFromFolder != null) {
                        items.add(
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'remove_folder',
                            icon: Icons.drive_file_move_rtl_outlined,
                            label: menuCtx.tRead('courses.remove_from_folder'),
                          ),
                        );
                      }
                      if (onManageCourse != null) {
                        items.add(
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'manage',
                            icon: Icons.tune_rounded,
                            label: menuCtx.tRead('courses.manage_course'),
                          ),
                        );
                      }
                      if (onShareCourse != null) {
                        items.add(
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'share',
                            icon: Icons.send_rounded,
                            label: menuCtx.tRead('share_course.menu_action'),
                          ),
                        );
                      }
                      if (onDeleteCourse != null) {
                        if (items.isNotEmpty) {
                          items.add(appPopupDivider(menuCtx));
                        }
                        items.add(
                          appPopupMenuItem(
                            context: menuCtx,
                            value: 'delete',
                            icon: Icons.delete_outline_rounded,
                            label: menuCtx.tRead('courses.delete_course_action'),
                            destructive: true,
                          ),
                        );
                      }
                      return items;
                    },
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: hasCover
                            ? Colors.black.withValues(alpha: 0.44)
                            : c.elevatedSurface.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(9),
                        border: hasCover
                            ? Border.all(
                                color: Colors.white.withValues(alpha: 0.20),
                                width: 0.8,
                              )
                            : Border.all(color: c.border, width: 0.9),
                      ),
                      child: Icon(
                        Icons.more_vert_rounded,
                        size: 16,
                        color: hasCover ? Colors.white : c.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
