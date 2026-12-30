import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/parent_monitoring_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';

/// Écran principal de l'espace Parent : liste multi-enfants & ajout par code élève à 10 chiffres.
class ParentDashboardPage extends StatefulWidget {
  final bool embedded;

  const ParentDashboardPage({
    super.key,
    this.embedded = false,
  });

  @override
  State<ParentDashboardPage> createState() => _ParentDashboardPageState();
}

class _ParentDashboardPageState extends State<ParentDashboardPage> {
  bool _loading = true;
  Object? _error;
  List<ChildOverviewItem> _children = [];

  @override
  void initState() {
    super.initState();
    _loadChildren();
  }

  Future<void> _loadChildren() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final list = await ParentMonitoringService.getChildrenOverview();
      if (mounted) {
        setState(() {
          _children = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  String _linkErrorMessage(BuildContext context, Object e) {
    if (e is ParentLinkException) {
      return switch (e.code) {
        'CODE_INVALID' => context.tRead('parent.err_code_invalid'),
        'CODE_NOT_FOUND' => context.tRead('parent.err_code_not_found'),
        'INVALID_STUDENT' => context.tRead('parent.err_invalid_student'),
        'GRADE_REQUIRED' => context.tRead('parent.err_grade_required'),
        'GRADE_NOT_ELIGIBLE' => context.tRead('parent.err_grade_not_eligible'),
        _ => e.code,
      };
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _showAddChildDialog() async {
    final codeCtrl = TextEditingController();
    String? dialogError;
    bool submitting = false;

    final linked = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            Future<void> submitCode() async {
              final raw = codeCtrl.text.replaceAll(RegExp(r'\D'), '');
              if (raw.length != 10) {
                setDialogState(() {
                  dialogError = ctx.tRead('parent.err_code_invalid');
                });
                return;
              }
              setDialogState(() {
                submitting = true;
                dialogError = null;
              });
              try {
                final res = await ParentMonitoringService.linkChildByCode(raw);
                if (ctx.mounted) Navigator.pop(ctx, res);
              } catch (e) {
                if (ctx.mounted) {
                  setDialogState(() {
                    submitting = false;
                    dialogError = _linkErrorMessage(ctx, e);
                  });
                }
              }
            }

            return AlertDialog(
              backgroundColor: c.cardSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              title: Row(
                children: [
                  Icon(Icons.person_add_alt_1_rounded, color: c.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ctx.t('parent.add_child_title'),
                      style: ctx.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      ctx.t('parent.add_child_body'),
                      style: ctx.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: codeCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 12,
                      textAlign: TextAlign.center,
                      style: ctx.text.titleLarge?.copyWith(
                        letterSpacing: 3,
                        fontWeight: FontWeight.w800,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d\s]')),
                      ],
                      decoration: InputDecoration(
                        hintText: '4829 105 374',
                        counterText: '',
                        filled: true,
                        fillColor: c.subtleSurface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        suffixIcon: IconButton(
                          tooltip: ctx.t('parent.paste_code'),
                          icon: const Icon(Icons.content_paste_rounded),
                          onPressed: () async {
                            final data = await Clipboard.getData(
                              Clipboard.kTextPlain,
                            );
                            final digits = (data?.text ?? '')
                                .replaceAll(RegExp(r'\D'), '');
                            if (digits.isNotEmpty) {
                              codeCtrl.text = digits.length == 10
                                  ? ParentMonitoringService.formatStudentCode(
                                      digits,
                                    )
                                  : digits.substring(
                                      0,
                                      digits.length.clamp(0, 10),
                                    );
                              setDialogState(() => dialogError = null);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: c.info.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: c.info.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        ctx.t('parent.eligibility_note'),
                        style: ctx.text.bodySmall?.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        dialogError!,
                        style: ctx.text.bodySmall?.copyWith(
                          color: c.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: submitting ? null : () => Navigator.pop(ctx, null),
                  child: Text(ctx.t('common.cancel')),
                ),
                FilledButton.icon(
                  onPressed: submitting ? null : submitCode,
                  icon: submitting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.link_rounded, size: 18),
                  label: Text(ctx.t('parent.link_btn')),
                ),
              ],
            );
          },
        );
      },
    );
    codeCtrl.dispose();

    if (linked != null && mounted) {
      final name = linked['username']?.toString() ?? 'Élève';
      final already = linked['already_linked'] == true;
      showUserSuccessSnackBar(
        context,
        already
            ? context.tRead('parent.already_linked_toast', {'name': name})
            : context.tRead('parent.linked_success_toast', {'name': name}),
      );
      await _loadChildren();
    }
  }

  Future<void> _confirmUnlink(ChildOverviewItem child) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('parent.unlink_title')),
        content: Text(
          ctx.tRead('parent.unlink_body', {'name': child.username}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ctx.colors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('parent.unlink_confirm')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ParentMonitoringService.unlinkParentStudent(child.linkId);
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('parent.unlinked_toast', {'name': child.username}),
        );
        await _loadChildren();
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  String _formatLastActivity(BuildContext context, DateTime? dt) {
    if (dt == null) return context.t('parent.no_activity_yet');
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inMinutes < 5) return context.t('parent.activity_just_now');
    if (diff.inHours < 1) {
      return context.t('parent.activity_mins', {'count': '${diff.inMinutes}'});
    }
    if (diff.inDays < 1) {
      return context.t('parent.activity_hours', {'count': '${diff.inHours}'});
    }
    return context.t('parent.activity_days', {'count': '${diff.inDays}'});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isEn = Localizations.localeOf(context).languageCode == 'en';

    final body = RefreshIndicator(
      onRefresh: _loadChildren,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              // ── En-tête + bouton Ajouter ─────────────────────────────────
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: c.primaryContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.family_restroom_rounded,
                            color: c.primary,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.t('parent.space_title'),
                              style: context.text.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              context.t(
                                'parent.space_subtitle',
                                {'count': '${_children.length}'},
                              ),
                              style: context.text.bodySmall?.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    AppButton(
                      label: context.t('parent.add_child_btn'),
                      icon: Icons.add_rounded,
                      onPressed: _showAddChildDialog,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 64),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                AppEmptyState(
                  icon: Icons.wifi_off_rounded,
                  title: context.t('parent.load_error_title'),
                  subtitle: _error.toString(),
                  actionLabel: context.t('common.retry'),
                  onAction: _loadChildren,
                )
              else if (_children.isEmpty)
                AppEmptyState(
                  icon: Icons.family_restroom_outlined,
                  title: context.t('parent.empty_title'),
                  subtitle: context.t('parent.empty_sub'),
                  actionLabel: context.t('parent.add_child_btn'),
                  onAction: _showAddChildDialog,
                )
              else
                ..._children.map((child) {
                  final gradeLabel = SchoolGrades.label(
                    child.schoolGrade,
                    fallbackLevel: child.schoolLevel,
                    english: isEn,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: AppCard(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      onTap: () {
                        context
                            .push(
                              '/parent/child/${child.studentId}',
                              extra: {
                                'username': child.username,
                                'avatar_url': child.avatarUrl,
                                'school_grade': child.schoolGrade,
                                'school_level': child.schoolLevel,
                              },
                            )
                            .then((_) => _loadChildren());
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              UserAvatar(
                                name: child.username,
                                avatarUrl: child.avatarUrl,
                                radius: 26,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      child.username,
                                      style: context.text.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: c.primaryContainer,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            gradeLabel,
                                            style: context.text.labelSmall
                                                ?.copyWith(
                                                  color: c.primary,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                        Text(
                                          _formatLastActivity(
                                            context,
                                            child.lastActivityAt,
                                          ),
                                          style: context.text.bodySmall
                                              ?.copyWith(
                                                color: c.textSecondary,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuButton<String>(
                                onSelected: (v) {
                                  if (v == 'unlink') _confirmUnlink(child);
                                },
                                itemBuilder: (ctx) => [
                                  PopupMenuItem(
                                    value: 'unlink',
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.link_off_rounded,
                                          size: 18,
                                          color: ctx.colors.error,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          ctx.t('parent.unlink_action'),
                                          style: TextStyle(
                                            color: ctx.colors.error,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _MetricPill(
                                icon: Icons.grade_rounded,
                                color: c.primary,
                                label:
                                    '${child.avgScorePct.toStringAsFixed(0)}% ${context.t('parent.avg_short')}',
                              ),
                              _MetricPill(
                                icon: Icons.check_circle_outline_rounded,
                                color: c.success,
                                label:
                                    '${child.completedNotions}/${child.totalNotions} ${context.t('parent.notions_short')}',
                              ),
                              _MetricPill(
                                icon: Icons.local_fire_department_rounded,
                                color: c.warning,
                                label:
                                    '${child.dailyChallengesCount} ${context.t('parent.challenges_short')}',
                              ),
                              _MetricPill(
                                icon: Icons.auto_stories_rounded,
                                color: c.info,
                                label:
                                    '${child.privateCoursesCount} ${context.t('parent.private_courses_short')}',
                              ),
                              _MetricPill(
                                icon: Icons.groups_rounded,
                                color: c.textSecondary,
                                label:
                                    '${child.groupsCount} ${context.t('parent.groups_short')}',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Text(
                                context.t('parent.open_child_space'),
                                style: context.text.labelMedium?.copyWith(
                                  color: c.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: c.primary,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(context.t('parent.space_title')),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: context.t('common.refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadChildren,
          ),
        ],
      ),
      body: body,
    );
  }
}

class _MetricPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;

  const _MetricPill({
    required this.icon,
    required this.color,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: c.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: context.text.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
