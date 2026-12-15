import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../modules/modules_registry.dart';

class ManageCustomCoursePage extends StatelessWidget {
  final String matiereId;

  const ManageCustomCoursePage({super.key, required this.matiereId});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final matiere = ModulesRegistry.getMatiere(matiereId);
    if (matiere == null) {
      return Scaffold(
        backgroundColor: c.background,
        appBar: AppBar(title: Text('Erreur', style: context.text.titleLarge)),
        body: const AppEmptyState(
          icon: Icons.menu_book_outlined,
          title: 'Cours introuvable',
          subtitle: 'Ce cours personnalisé n\'existe plus.',
        ),
      );
    }
    final nomCtrl = TextEditingController(text: matiere.nom);
    final descCtrl = TextEditingController(text: matiere.description);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text('Gérer — ${matiere.nom}', style: context.text.titleLarge),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
          ),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              TextField(
                controller: nomCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom du cours',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description',
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: 'Enregistrer',
                icon: Icons.save,
                fullWidth: true,
                onPressed: () async {
                  await context.read<CustomCoursesProvider>().updateCourseInfo(
                    matiereId,
                    nomCtrl.text.trim(),
                    descCtrl.text.trim(),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Cours mis à jour')),
                    );
                    Navigator.pop(context);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              AppButton(
                label: 'Supprimer ce cours',
                icon: Icons.delete_outline,
                variant: AppButtonVariant.outlined,
                color: c.error,
                fullWidth: true,
                onPressed: () => _confirmDelete(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final c = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer le cours ?'),
        content: const Text(
          'Le cours et sa progression seront supprimés. Cette action est irréversible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Supprimer', style: TextStyle(color: c.error)),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<CustomCoursesProvider>().deleteCourse(matiereId);
      if (context.mounted) {
        Navigator.pop(context);
      }
    }
  }
}
