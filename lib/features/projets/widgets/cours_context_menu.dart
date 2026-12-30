import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/models/projet.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/matiere.dart';
import '../../../core/providers/projets_provider.dart';
import '../../../core/providers/custom_courses_provider.dart';
import '../../../modules/modules_registry.dart';
import '../../course_builder/course_studio_page.dart';
import '../../course_builder/share_course_sheet.dart';

/// Affiche un menu contextuel (bottom sheet) au long-press sur un cours dans un projet.
Future<void> showCoursContextMenu(
  BuildContext context, {
  required String matiereId,
  required String projetId,
  required VoidCallback onRefresh,
}) async {
  await showModalBottomSheet(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CoursContextMenuContent(
      matiereId: matiereId,
      projetId: projetId,
      onRefresh: onRefresh,
    ),
  );
}

class _CoursContextMenuContent extends StatelessWidget {
  final String matiereId;
  final String projetId;
  final VoidCallback onRefresh;

  const _CoursContextMenuContent({
    required this.matiereId,
    required this.projetId,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final customProvider = context.read<CustomCoursesProvider>();
    final projetsProvider = context.read<ProjetsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    final matiere = ModulesRegistry.getMatiere(matiereId);
    if (matiere == null) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.help_rounded),
                title: Text(context.t('projects_ui.unknown')),
              ),
            ],
          ),
        ),
      );
    }
    final isCustom = customProvider.isCustomMatiere(matiereId);

    // Projet actuel (pour récupérer sa couleur)
    final projetActuel = projetsProvider.getProjetById(projetId);
    final color = projetActuel != null 
        ? Projet.colorFromHex(projetActuel.couleur)
        : Theme.of(context).primaryColor;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[700] : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    matiere.icone,
                    color: color,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      matiere.nom,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            if (isCustom) ...[
              _MenuItem(
                icon: Icons.edit_note_rounded,
                label: context.t('projects_ui.edit_content_studio'),
                color: const Color(0xFF6C63FF),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CourseStudioPage(matiereId: matiereId),
                      fullscreenDialog: true,
                    ),
                  ).then((_) => onRefresh());
                },
              ),
              _MenuItem(
                icon: Icons.edit_rounded,
                label: context.t('projects_ui.rename_course'),
                color: Theme.of(context).primaryColor,
                onTap: () {
                  Navigator.pop(context);
                  _showRenameDialog(context, matiere, customProvider);
                },
              ),
              _MenuItem(
                icon: Icons.description_rounded,
                label: context.t('projects_ui.edit_description'),
                color: Colors.orange,
                onTap: () {
                  Navigator.pop(context);
                  _showEditDescriptionDialog(context, matiere, customProvider);
                },
              ),
              _MenuItem(
                icon: Icons.send_rounded,
                label: context.t('share_course.menu_action'),
                color: Theme.of(context).colorScheme.primary,
                onTap: () {
                  Navigator.pop(context);
                  showShareCourseSheet(context, matiereId: matiereId);
                },
              ),
            ],
            _MenuItem(
              icon: Icons.add_circle_outline_rounded,
              label: context.t('projects_ui.add_to_other_project'),
              color: Colors.green,
              onTap: () {
                Navigator.pop(context);
                _showAddToProjectDialog(context, projetsProvider);
              },
            ),
            _MenuItem(
              icon: Icons.swap_horiz_rounded,
              label: context.t('projects_ui.transfer_to_other_project'),
              color: Colors.blue,
              onTap: () {
                Navigator.pop(context);
                _showTransferProjectDialog(context, projetsProvider);
              },
            ),
            _MenuItem(
              icon: Icons.remove_circle_outline_rounded,
              label: context.t('projects_ui.remove_from_project'),
              color: Colors.redAccent,
              onTap: () async {
                Navigator.pop(context);
                await projetsProvider.removeMatiereFromProjet(projetId, matiereId);
                onRefresh();
              },
            ),
            if (isCustom)
              _MenuItem(
                icon: Icons.delete_forever_rounded,
                label: context.t('projects_ui.delete_permanently'),
                color: Colors.red.shade700,
                onTap: () {
                  Navigator.pop(context);
                  _showDeleteDialog(context, customProvider);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _showRenameDialog(
    BuildContext context,
    Matiere matiere,
    CustomCoursesProvider customProvider,
  ) {
    final ctrl = TextEditingController(text: matiere.nom);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('projects_ui.rename_course')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: AppL10n.tr('projects_ui.new_name_label'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppL10n.tr('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              final nom = ctrl.text.trim();
              if (nom.isEmpty) return;
              Navigator.pop(ctx);
              await customProvider.updateCourseInfo(
                matiereId,
                nom,
                matiere.description,
              );
              onRefresh();
            },
            child: Text(AppL10n.tr('projects_ui.rename')),
          ),
        ],
      ),
    );
  }

  void _showEditDescriptionDialog(
    BuildContext context,
    Matiere matiere,
    CustomCoursesProvider customProvider,
  ) {
    final ctrl = TextEditingController(text: matiere.description);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('projects_ui.edit_description')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: AppL10n.tr('projects_ui.description_label'),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppL10n.tr('common.cancel')),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await customProvider.updateCourseInfo(
                matiereId,
                matiere.nom,
                ctrl.text.trim(),
              );
              onRefresh();
            },
            child: Text(AppL10n.tr('common.save')),
          ),
        ],
      ),
    );
  }

  void _showAddToProjectDialog(
    BuildContext context,
    ProjetsProvider projetsProvider,
  ) {
    final projetsCibles = projetsProvider.projets
        .where((p) => !p.matiereIds.contains(matiereId))
        .toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('projects_ui.add_to_project_title')),
        content: projetsCibles.isEmpty
            ? Text(AppL10n.tr('projects_ui.already_in_all_projects'))
            : SizedBox(
                width: double.maxFinite,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: projetsCibles.length,
                  itemBuilder: (context, index) {
                    final p = projetsCibles[index];
                    return ListTile(
                      leading: Icon(
                        Projet.iconFromKey(p.icone),
                        color: Projet.colorFromHex(p.couleur),
                      ),
                      title: Text(p.nom),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await projetsProvider.addMatiereToProjet(p.id, matiereId);
                        onRefresh();
                      },
                    );
                  },
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppL10n.tr('common.close')),
          ),
        ],
      ),
    );
  }

  void _showTransferProjectDialog(
    BuildContext context,
    ProjetsProvider projetsProvider,
  ) {
    final projetsCibles = projetsProvider.projets
        .where((p) => p.id != projetId && !p.matiereIds.contains(matiereId))
        .toList();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppL10n.tr('projects_ui.transfer_to_project_title')),
        content: projetsCibles.isEmpty
            ? Text(AppL10n.tr('projects_ui.no_other_project_transfer'))
            : SizedBox(
                width: double.maxFinite,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: projetsCibles.length,
                  itemBuilder: (context, index) {
                    final p = projetsCibles[index];
                    return ListTile(
                      leading: Icon(
                        Projet.iconFromKey(p.icone),
                        color: Projet.colorFromHex(p.couleur),
                      ),
                      title: Text(p.nom),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await projetsProvider.transfererMatiere(
                          projetId,
                          p.id,
                          matiereId,
                        );
                        onRefresh();
                      },
                    );
                  },
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppL10n.tr('common.close')),
          ),
        ],
      ),
    );
  }

  void _showDeleteDialog(
    BuildContext context,
    CustomCoursesProvider customProvider,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.warning_rounded, color: Colors.red, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(AppL10n.tr('projects_ui.delete_permanently'))),
          ],
        ),
        content: Text(
          AppL10n.tr('projects_ui.delete_course_warning'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(AppL10n.tr('common.cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await customProvider.deleteCourse(matiereId);
              onRefresh();
            },
            child: Text(
              AppL10n.tr('common.delete'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _MenuItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(label, style: const TextStyle(fontSize: 15)),
      onTap: onTap,
    );
  }
}
