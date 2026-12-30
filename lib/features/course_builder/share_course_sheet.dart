import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/services/course_share_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';

/// Ouvre une feuille modale permettant de partager un cours personnalisé
/// en interne avec un autre élève ou un enseignant.
Future<bool> showShareCourseSheet(
  BuildContext context, {
  required String matiereId,
}) async {
  final customProvider = context.read<CustomCoursesProvider>();
  final module = customProvider.modules
      .where((m) => m.matiere.id == matiereId)
      .firstOrNull;
  if (module == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tRead('share_course.course_not_found')),
      ),
    );
    return false;
  }

  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ShareCourseSheetContent(package: module.package),
  );
  return sent == true;
}

class _ShareCourseSheetContent extends StatefulWidget {
  final CustomCoursePackage package;

  const _ShareCourseSheetContent({required this.package});

  @override
  State<_ShareCourseSheetContent> createState() =>
      _ShareCourseSheetContentState();
}

class _ShareCourseSheetContentState extends State<_ShareCourseSheetContent> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  Timer? _debounce;

  String _roleFilter = 'all'; // all | student | teacher
  bool _loading = true;
  bool _sending = false;
  List<ShareRecipient> _recipients = const [];
  ShareRecipient? _selected;

  @override
  void initState() {
    super.initState();
    _loadRecipients();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRecipients() async {
    if (mounted) setState(() => _loading = true);
    try {
      final list = await CourseShareService.searchRecipients(
        query: _searchCtrl.text,
        roleFilter: _roleFilter,
      );
      if (mounted) {
        setState(() {
          _recipients = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 280), _loadRecipients);
  }

  Future<void> _send() async {
    final target = _selected;
    if (target == null || _sending) return;
    setState(() => _sending = true);
    try {
      await CourseShareService.shareCourse(
        package: widget.package,
        recipientId: target.id,
        note: _noteCtrl.text,
      );
      if (!mounted) return;
      showUserSuccessSnackBar(
        context,
        context.tRead('share_course.sent_toast', {'name': target.username}),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final pkg = widget.package;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        decoration: BoxDecoration(
          color: c.cardSurface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Row(
                children: [
                  Icon(Icons.send_rounded, color: c.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.t('share_course.sheet_title'),
                      style: context.text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ],
              ),
            ),
            // Résumé du cours
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: pkg.matiere.couleur.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        pkg.matiere.icone,
                        color: pkg.matiere.couleur,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pkg.matiere.nom,
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            '${pkg.notions.length} ${context.t('parent.chapters_short')} • ${pkg.lecons.length} ${context.t('parent.lessons_short')} • ${pkg.exercices.length} ${context.t('parent.exercises_short')}',
                            style: context.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Filtres de rôle + recherche
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      AppChip(
                        label: context.t('share_course.filter_all'),
                        selected: _roleFilter == 'all',
                        onTap: () {
                          setState(() => _roleFilter = 'all');
                          _loadRecipients();
                        },
                      ),
                      AppChip(
                        label: context.t('share_course.filter_students'),
                        selected: _roleFilter == 'student',
                        onTap: () {
                          setState(() => _roleFilter = 'student');
                          _loadRecipients();
                        },
                      ),
                      AppChip(
                        label: context.t('share_course.filter_teachers'),
                        selected: _roleFilter == 'teacher',
                        onTap: () {
                          setState(() => _roleFilter = 'teacher');
                          _loadRecipients();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AppTextFormField(
                    controller: _searchCtrl,
                    hintText: context.t('share_course.search_hint'),
                    prefixIcon: Icons.search_rounded,
                    onChanged: _onSearchChanged,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Liste des destinataires
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _recipients.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: AppEmptyState(
                        icon: Icons.person_search_rounded,
                        title: context.t('share_course.no_recipients_title'),
                        subtitle: context.t('share_course.no_recipients_sub'),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: 4,
                      ),
                      itemCount: _recipients.length,
                      itemBuilder: (context, idx) {
                        final r = _recipients[idx];
                        final selected = _selected?.id == r.id;
                        final isTeacher = r.role == 'teacher' || r.role == 'admin';

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            onTap: () => setState(() => _selected = r),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? c.primaryContainer
                                    : c.subtleSurface,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                                border: Border.all(
                                  color: selected ? c.primary : c.border,
                                  width: selected ? 1.6 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  UserAvatar(
                                    name: r.username,
                                    avatarUrl: r.avatarUrl,
                                    radius: 19,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                r.username,
                                                style: context.text.titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (r.isVerified) ...[
                                              const SizedBox(width: 4),
                                              Icon(
                                                Icons.verified_rounded,
                                                size: 15,
                                                color: c.info,
                                              ),
                                            ],
                                          ],
                                        ),
                                        Wrap(
                                          spacing: 6,
                                          children: [
                                            Text(
                                              isTeacher
                                                  ? context.t(
                                                      'auth.role_teacher',
                                                    )
                                                  : context.t(
                                                      'auth.role_student',
                                                    ),
                                              style: context.text.labelSmall
                                                  ?.copyWith(
                                                    color: isTeacher
                                                        ? c.info
                                                        : c.textSecondary,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                            if (r.isFriend)
                                              Text(
                                                '• ${context.t('share_course.friend_badge')}',
                                                style: context.text.labelSmall
                                                    ?.copyWith(
                                                      color: c.success,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    selected
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color:
                                        selected ? c.primary : c.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            // Note optionnelle + bouton Envoyer
            Container(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                10,
                AppSpacing.md,
                AppSpacing.md,
              ),
              decoration: BoxDecoration(
                color: c.cardSurface,
                border: Border(top: BorderSide(color: c.divider)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextFormField(
                    controller: _noteCtrl,
                    hintText: context.t('share_course.note_hint'),
                    prefixIcon: Icons.sticky_note_2_outlined,
                    maxLength: 200,
                  ),
                  const SizedBox(height: 8),
                  AppButton(
                    label: context.t('share_course.send_btn'),
                    icon: Icons.send_rounded,
                    loading: _sending,
                    fullWidth: true,
                    onPressed:
                        (_selected == null || _sending) ? null : _send,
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
