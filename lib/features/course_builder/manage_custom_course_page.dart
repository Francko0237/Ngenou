import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../modules/modules_registry.dart';
import 'share_course_sheet.dart';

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
        appBar: AppBar(title: Text(context.t('common.error'), style: context.text.titleLarge)),
        body: AppEmptyState(
          icon: Icons.menu_book_outlined,
          title: context.t('builder_ui.course_not_found_title'),
          subtitle: context.t('builder_ui.course_not_found_sub'),
        ),
      );
    }
    final nomCtrl = TextEditingController(text: matiere.nom);
    final descCtrl = TextEditingController(text: matiere.description);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(context.t('builder_ui.manage_title', {'name': matiere.nom}), style: context.text.titleLarge),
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
                decoration: InputDecoration(
                  labelText: context.t('builder_ui.course_name_label'),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: context.t('builder_ui.description_label'),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: context.t('common.save'),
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
                      SnackBar(content: Text(context.tRead('builder_ui.course_updated'))),
                    );
                    Navigator.pop(context);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              AppButton(
                label: context.t('share_course.menu_action'),
                icon: Icons.send_rounded,
                variant: AppButtonVariant.outlined,
                fullWidth: true,
                onPressed: () =>
                    showShareCourseSheet(context, matiereId: matiereId),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                label: context.t('builder_ui.delete_course_btn'),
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
        title: Text(ctx.t('builder_ui.delete_course_title')),
        content: Text(
          ctx.t('builder_ui.delete_course_body'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.t('common.cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.t('common.delete'), style: TextStyle(color: c.error)),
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
