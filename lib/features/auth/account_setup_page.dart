import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/parent_monitoring_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/ngenou_feedback.dart';

/// Page de configuration initiale unifiée (après Google Sign-In ou
/// soumission de justificatif après inscription Enseignant par email/téléphone).
class AccountSetupPage extends StatefulWidget {
  final bool initialTeacherMode;

  const AccountSetupPage({
    super.key,
    this.initialTeacherMode = false,
  });

  @override
  State<AccountSetupPage> createState() => _AccountSetupPageState();
}

class _AccountSetupPageState extends State<AccountSetupPage> {
  final _formKey = GlobalKey<FormState>();
  final _subjectsCtrl = TextEditingController();
  final _motivationCtrl = TextEditingController();

  String _selectedRole = 'student'; // 'student' | 'parent' | 'teacher'
  String _selectedGrade = '6eme';
  Uint8List? _docBytes;
  String? _docName;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialTeacherMode) {
      _selectedRole = 'teacher';
    }
  }

  @override
  void dispose() {
    _subjectsCtrl.dispose();
    _motivationCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickProofDocument() async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        setState(() => _error = context.tRead('profile.file_read_error'));
        return;
      }
      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        setState(() => _error = context.tRead('profile.file_too_large_5mb'));
        return;
      }

      setState(() {
        _docBytes = bytes;
        _docName = file.name;
        _error = null;
      });
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _submit() async {
    if (_selectedRole == 'teacher') {
      if (!_formKey.currentState!.validate()) return;
      if (_docBytes == null || _docBytes!.isEmpty || _docName == null) {
        setState(() => _error = context.tRead('onboarding.err_proof_required'));
        return;
      }
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final currentUsername = await AuthService.getUsername();

      if (_selectedRole == 'parent') {
        await AuthService.completeAccountSetup(
          role: 'parent',
          username: currentUsername,
        );
        if (!mounted) return;
        showUserSuccessSnackBar(
          context,
          context.tRead('onboarding.parent_ready_toast'),
        );
        context.go('/');
        return;
      }

      if (_selectedRole == 'teacher') {
        // Toujours créer/configurer le compte en student tant que l'admin n'a pas validé.
        await AuthService.completeAccountSetup(
          role: 'student',
          schoolLevel: 'superieur',
          schoolGrade: 'superieur',
          username: currentUsername,
        );
        await AuthService.submitTeacherRequest(
          motivation: _motivationCtrl.text.trim(),
          subjectAreas: _subjectsCtrl.text.trim(),
          documentBytes: _docBytes,
          documentName: _docName,
          requireDocument: true,
        );
        if (!mounted) return;
        showUserSuccessSnackBar(
          context,
          context.tRead('onboarding.teacher_submitted_toast'),
        );
        context.go('/');
        return;
      }

      // Élève / Étudiant
      final derivedLevel = SchoolGrades.levelForGrade(_selectedGrade);
      await AuthService.completeAccountSetup(
        role: 'student',
        schoolLevel: derivedLevel,
        schoolGrade: _selectedGrade,
        username: currentUsername,
      );
      if (!mounted) return;
      showUserSuccessSnackBar(
        context,
        context.tRead('onboarding.student_ready_toast'),
      );
      context.go('/');
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    final isEligibleForParent = SchoolGrades.parentEligible.contains(_selectedGrade);

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Image.asset('assets/images/logo.png', height: 28, width: 28),
            const SizedBox(width: 10),
            Text(
              context.t('onboarding.title'),
              style: context.text.titleLarge,
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.t('onboarding.subtitle'),
                      style: context.text.bodyMedium?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // ── Choix du rôle ─────────────────────────────────────────
                    Text(
                      context.t('auth.you_are'),
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: _RoleOptionCard(
                            icon: Icons.school_rounded,
                            label: context.t('auth.role_student'),
                            selected: _selectedRole == 'student',
                            onTap: () => setState(() {
                              _selectedRole = 'student';
                              _error = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _RoleOptionCard(
                            icon: Icons.family_restroom_rounded,
                            label: context.t('auth.role_parent'),
                            selected: _selectedRole == 'parent',
                            onTap: () => setState(() {
                              _selectedRole = 'parent';
                              _error = null;
                            }),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _RoleOptionCard(
                            icon: Icons.co_present_rounded,
                            label: context.t('auth.role_teacher'),
                            selected: _selectedRole == 'teacher',
                            onTap: () => setState(() {
                              _selectedRole = 'teacher';
                              _error = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // ── Bloc spécifique Élève ─────────────────────────────────
                    if (_selectedRole == 'student')
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.t('onboarding.choose_grade'),
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.sm,
                              children: SchoolGrades.all.map((grade) {
                                return AppChip(
                                  label: SchoolGrades.label(
                                    grade,
                                    english: isEn,
                                  ),
                                  selected: _selectedGrade == grade,
                                  onTap: () => setState(() {
                                    _selectedGrade = grade;
                                  }),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: (isEligibleForParent ? c.success : c.info)
                                    .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(
                                  color: (isEligibleForParent ? c.success : c.info)
                                      .withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isEligibleForParent
                                        ? Icons.verified_user_rounded
                                        : Icons.info_outline_rounded,
                                    size: 18,
                                    color: isEligibleForParent ? c.success : c.info,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      isEligibleForParent
                                          ? context.t('onboarding.parent_code_included')
                                          : context.t('onboarding.parent_code_not_needed'),
                                      style: context.text.bodySmall?.copyWith(
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                    // ── Bloc spécifique Parent ────────────────────────────────
                    if (_selectedRole == 'parent')
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.family_restroom_rounded, color: c.primary),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    context.t('onboarding.parent_info_title'),
                                    style: context.text.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              context.t('onboarding.parent_info_body'),
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),

                    // ── Bloc spécifique Enseignant ────────────────────────────
                    if (_selectedRole == 'teacher')
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: c.info.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(
                                  color: c.info.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(Icons.hourglass_top_rounded, size: 18, color: c.info),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      context.t('onboarding.teacher_notice'),
                                      style: context.text.bodySmall?.copyWith(
                                        color: c.textPrimary,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            AppTextFormField(
                              controller: _subjectsCtrl,
                              labelText: context.t('onboarding.teacher_subjects_label'),
                              hintText: context.t('onboarding.teacher_subjects_hint'),
                              prefixIcon: Icons.menu_book_rounded,
                              validator: (v) => (v == null || v.trim().isEmpty)
                                  ? context.tRead('onboarding.err_subjects_required')
                                  : null,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            AppTextFormField(
                              controller: _motivationCtrl,
                              labelText: context.t('onboarding.teacher_motivation_label'),
                              hintText: context.t('onboarding.teacher_motivation_hint'),
                              maxLines: 3,
                              validator: (v) => (v == null || v.trim().length < 15)
                                  ? context.tRead('onboarding.err_motivation_short')
                                  : null,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              context.t('onboarding.teacher_proof_label'),
                              style: context.text.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              context.t('onboarding.teacher_proof_hint'),
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            OutlinedButton.icon(
                              onPressed: _submitting ? null : _pickProofDocument,
                              icon: Icon(
                                _docName != null
                                    ? Icons.check_circle_rounded
                                    : Icons.upload_file_rounded,
                                color: _docName != null ? c.success : c.primary,
                              ),
                              label: Text(
                                _docName ?? context.t('onboarding.teacher_upload_btn'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),

                    if (_error != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.error.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(
                            color: c.error.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          _error!,
                          style: context.text.bodySmall?.copyWith(
                            color: c.error,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: AppSpacing.lg),
                    AppButton(
                      label: _selectedRole == 'teacher'
                          ? context.t('onboarding.submit_teacher_btn')
                          : context.t('onboarding.continue_btn'),
                      loading: _submitting,
                      onPressed: _submitting ? null : _submit,
                      icon: _selectedRole == 'teacher'
                          ? Icons.send_rounded
                          : Icons.arrow_forward_rounded,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RoleOptionCard({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppDurations.normal,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? c.primaryContainer : c.subtleSurface,
          borderRadius: BorderRadius.circular(AppRadius.bubble),
          border: Border.all(
            color: selected ? c.primary : c.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? c.primary : c.textSecondary, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? c.primary : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
