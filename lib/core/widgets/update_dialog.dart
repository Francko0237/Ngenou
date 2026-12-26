import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';
import '../localization/app_l10n.dart';
import '../services/app_update_service.dart';

/// Boîte de dialogue de mise à jour Ngenou (Mobile & PC Windows).
/// Redirige l'utilisateur vers la page Nouveautés du site officiel (`https://www.ngenou.top/nouveautes`).
class UpdateDialog extends StatelessWidget {
  final String versionName;
  final int versionCode;
  final String title;
  final String notes;
  final String apkUrl;
  final String windowsUrl;
  final bool forceUpdate;
  final List<Map<String, String>> features;

  const UpdateDialog({
    super.key,
    required this.versionName,
    required this.versionCode,
    required this.title,
    required this.notes,
    this.apkUrl = '',
    this.windowsUrl = '',
    required this.forceUpdate,
    this.features = const [],
  });

  Future<void> _handleUpdate(BuildContext context) async {
    if (!forceUpdate && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    await AppUpdateService.openNouveautesPage();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return PopScope(
      canPop: !forceUpdate,
      child: AlertDialog(
        backgroundColor: c.cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
          side: BorderSide(color: c.border, width: 1.2),
        ),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        title: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101B3A),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c.primary.withValues(alpha: 0.35),
                      width: 1.4,
                    ),
                  ),
                  child: Image.asset(
                    'assets/images/desktop_app_icon.png',
                    fit: BoxFit.contain,
                  ),
                ),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      color: forceUpdate ? c.error : c.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.cardSurface, width: 2),
                    ),
                    child: const Icon(
                      Icons.system_update_rounded,
                      color: Colors.white,
                      size: 11.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    forceUpdate
                        ? context.t('update.required_title')
                        : context.t('update.title'),
                    style: context.text.titleLarge?.copyWith(fontSize: 18),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.t('update.version_label', {'version': versionName}),
                    style: context.text.labelMedium?.copyWith(
                      color: forceUpdate ? c.error : c.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420, maxHeight: 380),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (title.isNotEmpty) ...[
                  Text(
                    title,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (notes.isNotEmpty) ...[
                  Text(
                    notes,
                    style: context.text.bodyMedium?.copyWith(
                      color: c.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (features.isNotEmpty) ...[
                  Text(
                    context.t('update.whats_new'),
                    style: context.text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...features.map(
                    (feature) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 3, right: 10),
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: c.success,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  feature['title'] ?? '',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                                if ((feature['body'] ?? '').isNotEmpty)
                                  Text(
                                    feature['body']!,
                                    style: context.text.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (forceUpdate) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.error.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: c.error,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.t('update.mandatory'),
                            style: context.text.bodySmall?.copyWith(
                              color: c.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(
                      color: c.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.open_in_new_rounded,
                        size: 16,
                        color: c.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.t('update.redirect_hint'),
                          style: context.text.bodySmall?.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          if (!forceUpdate)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                context.t('update.later'),
                style: TextStyle(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          FilledButton.icon(
            onPressed: () => _handleUpdate(context),
            style: FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            ),
            icon: const Icon(Icons.system_update_alt_rounded, size: 18),
            label: Text(
              context.t('update.update_now'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
