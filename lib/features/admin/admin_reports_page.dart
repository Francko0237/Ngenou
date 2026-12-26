import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/admin_moderation_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../social/post_detail_page.dart';
import '../social/public_profile_page.dart';

/// Tableau de bord administrateur pour traiter les signalements
/// d'utilisateurs, de publications et de commentaires.
class AdminReportsPage extends StatefulWidget {
  final bool embedded;
  const AdminReportsPage({super.key, this.embedded = false});

  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  bool _loading = true;
  Object? _error;
  List<ContentReportEntry> _reports = [];
  int _tabIndex = 0; // 0 = pending, 1 = handled, 2 = all

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await AdminModerationService.fetchReports(
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _reports = list;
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

  List<ContentReportEntry> get _filtered {
    return switch (_tabIndex) {
      0 => _reports.where((r) => r.status == 'pending').toList(),
      1 => _reports.where((r) => r.status != 'pending').toList(),
      _ => _reports,
    };
  }

  (String label, IconData icon, AppSemanticTone tone) _targetMeta(
    BuildContext context,
    String targetType,
  ) {
    return switch (targetType) {
      'user' => (
        context.t('admin.report_target_user'),
        Icons.person_outline_rounded,
        AppSemanticTone.warning,
      ),
      'comment' => (
        context.t('admin.report_target_comment'),
        Icons.chat_bubble_outline_rounded,
        AppSemanticTone.info,
      ),
      _ => (
        context.t('admin.report_target_post'),
        Icons.article_outlined,
        AppSemanticTone.primary,
      ),
    };
  }

  (String label, AppSemanticTone tone) _statusMeta(
    BuildContext context,
    String status,
  ) {
    return switch (status) {
      'pending' => (
        context.t('admin.report_status_pending'),
        AppSemanticTone.warning,
      ),
      'reviewed' => (
        context.t('admin.report_status_reviewed'),
        AppSemanticTone.info,
      ),
      'dismissed' => (
        context.t('admin.report_status_dismissed'),
        AppSemanticTone.neutral,
      ),
      'action_taken' => (
        context.t('admin.report_status_action_taken'),
        AppSemanticTone.success,
      ),
      _ => (status, AppSemanticTone.neutral),
    };
  }

  String _formatDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    final hh = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    return '$dd/$mm • $hh:$min';
  }

  Future<void> _openReportedPost(ContentReportEntry r) async {
    final postId = r.targetPostId;
    if (postId == null || postId.isEmpty) return;
    try {
      final post = await SocialPostsService.fetchPostById(postId);
      if (!mounted) return;
      if (post == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tRead('admin.report_post_unavailable')),
          ),
        );
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PostDetailPage(
            post: post,
            openCommentsOnLoad: r.targetType == 'comment',
          ),
        ),
      );
      if (mounted) await _load(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _setStatus(ContentReportEntry r, String status) async {
    try {
      await AdminModerationService.updateReportStatus(
        reportId: r.id,
        status: status,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('admin.report_updated_snack'),
        );
      }
      await _load(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _deleteContent(ContentReportEntry r) async {
    try {
      await AdminModerationService.deleteReportedContent(
        reportId: r.id,
        targetType: r.targetType,
        targetId: r.targetId,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('admin.report_content_deleted_snack'),
        );
      }
      await _load(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _revokeTeacher(ContentReportEntry r) async {
    final targetId = r.targetUserId;
    final targetName = r.targetUserName ?? context.tRead('admin.teacher_default_user');
    if (targetId == null) return;

    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('social_chat.revoke_teacher_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ctx.tRead('social_chat.revoke_teacher_body', {
                'name': targetName,
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: ctx.tRead('social_chat.revoke_teacher_reason_label'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('social_chat.revoke_teacher_action')),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();

    if (ok != true) return;

    try {
      await AdminModerationService.revokeTeacherRole(
        userId: targetId,
        reason: reason,
      );
      await AdminModerationService.updateReportStatus(
        reportId: r.id,
        status: 'action_taken',
        adminNote: reason,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.revoke_teacher_success', {
            'name': targetName,
          }),
        );
      }
      await _load(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = _filtered;
    final pendingCount = _reports.where((r) => r.isPending).length;

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AppTabBar(
                      labels: [
                        '${context.t('admin.reports_filter_pending')} ($pendingCount)',
                        context.t('admin.reports_filter_handled'),
                        context.t('admin.reports_filter_all'),
                      ],
                      selectedIndex: _tabIndex,
                      scrollable: false,
                      onChanged: (idx) => setState(() => _tabIndex = idx),
                    ),
                  ),
                  if (widget.embedded) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: context.t('common.refresh'),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: () => _load(forceRefresh: true),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? NgenouErrorView(
                      error: _error!,
                      onRetry: () => _load(forceRefresh: true),
                    )
                  : items.isEmpty
                  ? AppEmptyState(
                      icon: Icons.verified_user_outlined,
                      title: context.t('admin.reports_empty_title'),
                      subtitle: context.t('admin.reports_empty_sub'),
                    )
                  : RefreshIndicator(
                      color: c.primary,
                      onRefresh: () => _load(forceRefresh: true),
                      child: ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: items.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 12),
                        itemBuilder: (_, idx) => _buildReportCard(items[idx]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: c.divider),
        ),
        title: Text(
          context.t('admin.reports_page_title'),
          style: context.text.titleLarge,
        ),
        actions: [
          IconButton(
            tooltip: context.t('common.refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => _load(forceRefresh: true),
          ),
        ],
      ),
      body: content,
    );
  }

  Widget _buildReportCard(ContentReportEntry r) {
    final c = context.colors;
    final tgtMeta = _targetMeta(context, r.targetType);
    final stsMeta = _statusMeta(context, r.status);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppBadge(
                label: tgtMeta.$1,
                icon: tgtMeta.$2,
                tone: tgtMeta.$3,
              ),
              const SizedBox(width: 8),
              AppBadge(
                label: stsMeta.$1,
                tone: stsMeta.$2,
              ),
              const Spacer(),
              Text(
                _formatDate(r.createdAt),
                style: context.text.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            r.reason,
            style: context.text.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (r.details != null && r.details!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              r.details!.trim(),
              style: context.text.bodyMedium?.copyWith(
                color: c.textSecondary,
                height: 1.4,
              ),
            ),
          ],
          if (r.contentPreview != null && r.contentPreview!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.subtleSurface,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.border),
              ),
              child: Text(
                r.contentPreview!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  color: c.textPrimary,
                  height: 1.35,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                context.t('admin.report_by', {'name': r.reporterName}),
                style: context.text.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (r.targetUserName != null)
                Text(
                  context.t('admin.report_target_label', {
                    'name': r.targetUserName!,
                  }),
                  style: context.text.bodySmall?.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if ((r.targetType == 'post' || r.targetType == 'comment') &&
                  r.targetPostId != null)
                AppButton(
                  label: context.t('admin.report_view_post'),
                  icon: Icons.article_outlined,
                  variant: AppButtonVariant.tonal,
                  onPressed: () => _openReportedPost(r),
                )
              else if (r.targetUserId != null)
                AppButton(
                  label: context.t('admin.report_view_profile'),
                  icon: Icons.person_outline_rounded,
                  variant: AppButtonVariant.tonal,
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PublicProfilePage(
                        userId: r.targetUserId!,
                        initialName: r.targetUserName,
                      ),
                    ),
                  ).then((_) => _load(forceRefresh: true)),
                ),
              if (r.isPending &&
                  (r.targetType == 'post' || r.targetType == 'comment'))
                AppButton(
                  label: context.t('admin.report_delete_content'),
                  icon: Icons.delete_outline_rounded,
                  variant: AppButtonVariant.outlined,
                  color: c.error,
                  onPressed: () => _deleteContent(r),
                ),
              if (r.targetUserId != null && r.targetUserRole == 'teacher')
                AppButton(
                  label: context.t('social_chat.revoke_teacher_action'),
                  icon: Icons.person_off_outlined,
                  variant: AppButtonVariant.outlined,
                  color: c.error,
                  onPressed: () => _revokeTeacher(r),
                ),
              if (r.isPending) ...[
                AppButton(
                  label: context.t('admin.report_mark_reviewed'),
                  icon: Icons.check_rounded,
                  variant: AppButtonVariant.primary,
                  onPressed: () => _setStatus(r, 'reviewed'),
                ),
                AppButton(
                  label: context.t('admin.report_dismiss'),
                  variant: AppButtonVariant.text,
                  onPressed: () => _setStatus(r, 'dismissed'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
