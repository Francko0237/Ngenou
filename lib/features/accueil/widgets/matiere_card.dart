import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/utils/course_context_mapper.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_network_image.dart';
import '../../../core/widgets/app_popup_menu.dart';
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

    return Opacity(
      opacity: isAvailable ? 1.0 : 0.6,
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
                  // ─── Visuel haut : Image de couverture ou SVG de fallback ───
                  Expanded(
                    flex: 62,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(AppRadius.card - 1),
                      ),
                      child: _buildCourseCoverWidget(
                        context: context,
                        coverImageUrl: coverImageUrl,
                        titre: titre,
                        icon: icon,
                        couleur: cardCouleur,
                        isDark: isDark,
                      ),
                    ),
                  ),
                  // ─── Contenu bas : Titre et Progression ───
                  Expanded(
                    flex: 38,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          Text(
                            titre,
                            style: context.text.titleSmall?.copyWith(
                              fontSize: 13,
                              height: 1.2,
                              color: c.textPrimary,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          if (isAvailable && progression > 0) ...[
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      context.t('social_posts.matiere_progress'),
                                      style: context.text.bodySmall?.copyWith(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      '${progression.toStringAsFixed(0)}%',
                                      style: context.text.labelSmall?.copyWith(
                                        fontSize: 10.5,
                                        color: progression == 100
                                            ? c.success
                                            : cardCouleur,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: progression / 100,
                                    backgroundColor: c.subtleSurface,
                                    valueColor: AlwaysStoppedAnimation(
                                      progression == 100
                                          ? c.success
                                          : cardCouleur,
                                    ),
                                    minHeight: 4,
                                  ),
                                ),
                              ],
                            ),
                          ] else if (isAvailable) ...[
                            Row(
                              children: [
                                Icon(
                                  Icons.play_circle_outline_rounded,
                                  size: 13,
                                  color: cardCouleur,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  context.t('social_posts.matiere_start'),
                                  style: context.text.labelSmall?.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: cardCouleur,
                                  ),
                                ),
                              ],
                            ),
                          ] else ...[
                            Text(
                              context.t('social_posts.matiere_coming_soon'),
                              style: context.text.bodySmall?.copyWith(
                                fontSize: 10,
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
              // Badge pour les cours personnalisés ou publics
              if (isCustom)
                Positioned(
                  top: 8,
                  left: _hasMenu ? 8 : null,
                  right: _hasMenu ? null : 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isPublic
                          ? c.info.withValues(alpha: 0.9)
                          : Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: isPublic
                          ? Border.all(
                              color: c.onPrimary.withValues(alpha: 0.45),
                              width: 0.8,
                            )
                          : null,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPublic ? Icons.public_rounded : Icons.person_rounded,
                          size: 10,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          isPublic
                              ? context.t('social_posts.matiere_badge_public')
                              : context.t('social_posts.matiere_badge_custom'),
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 9,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // Menu contextuel discret (ranger, gérer, supprimer)
              if (_hasMenu)
                Positioned(
                  top: 6,
                  right: 6,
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
                        color: Colors.black.withValues(alpha: 0.42),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.more_vert_rounded,
                        size: 16,
                        color: Colors.white,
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

  Widget _buildCourseCoverWidget({
    required BuildContext context,
    required String? coverImageUrl,
    required String titre,
    required IconData icon,
    required Color couleur,
    required bool isDark,
  }) {
    if (coverImageUrl != null && coverImageUrl.trim().isNotEmpty) {
      final cover = coverImageUrl.trim();
      if (cover.startsWith('data:image')) {
        try {
          final commaIdx = cover.indexOf(',');
          final base64Str =
              commaIdx != -1 ? cover.substring(commaIdx + 1) : cover;
          final bytes = base64Decode(base64Str);
          return Image.memory(
            bytes,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            errorBuilder: (_, __, ___) => _buildCourseSvgFallback(
              context,
              titre,
              icon,
              couleur,
              isDark,
            ),
          );
        } catch (_) {}
      } else if (cover.startsWith('http')) {
        return AppNetworkImage(
          url: cover,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          showErrorLabel: false,
          errorWidget: _buildCourseSvgFallback(
            context,
            titre,
            icon,
            couleur,
            isDark,
          ),
        );
      } else if (cover.startsWith('assets/')) {
        return Image.asset(
          cover,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildCourseSvgFallback(
            context,
            titre,
            icon,
            couleur,
            isDark,
          ),
        );
      } else {
        return Image.file(
          File(cover),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildCourseSvgFallback(
            context,
            titre,
            icon,
            couleur,
            isDark,
          ),
        );
      }
    }

    return _buildCourseSvgFallback(context, titre, icon, couleur, isDark);
  }

  Widget _buildCourseSvgFallback(
    BuildContext context,
    String titre,
    IconData icon,
    Color couleur,
    bool isDark,
  ) {
    final svgAsset = CourseContextMapper.getSvgForCourse(titre, icon);
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            couleur.withValues(alpha: isDark ? 0.35 : 0.22),
            couleur.withValues(alpha: isDark ? 0.15 : 0.08),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        svgAsset,
        width: 38,
        height: 38,
        colorFilter: ColorFilter.mode(
          isDark
              ? couleur
              : (couleur.computeLuminance() > 0.6
                  ? context.colors.textPrimary
                  : couleur),
          BlendMode.srcIn,
        ),
      ),
    );
  }
}
