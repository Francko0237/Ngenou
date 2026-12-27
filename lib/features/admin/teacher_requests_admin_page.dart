import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/admin_moderation_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/fullscreen_image_viewer.dart';
import '../../core/widgets/ngenou_feedback.dart';

class TeacherRequestsAdminPage extends StatefulWidget {
  final bool embedded;
  const TeacherRequestsAdminPage({super.key, this.embedded = false});

  @override
  State<TeacherRequestsAdminPage> createState() =>
      _TeacherRequestsAdminPageState();
}

class _TeacherRequestsAdminPageState extends State<TeacherRequestsAdminPage> {
  bool _loading = true;
  Object? _error;
  List<Map<String, dynamic>> _requests = [];
  String _filter = 'pending';

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  Future<void> _loadRequests() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await AuthService.getTeacherRequestsForAdmin();
      if (mounted) {
        setState(() {
          _requests = rows;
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

  Future<void> _openDocument(Map<String, dynamic> req) async {
    final path = req['document_path'] as String?;
    final name = req['document_name'] as String? ??
        context.tRead('admin.teacher_default_doc_name');
    if (path == null || path.isEmpty) return;

    try {
      final signedUrl = await AuthService.getTeacherDocumentSignedUrl(path);
      if (!mounted) return;

      final isPdf = name.toLowerCase().endsWith('.pdf');
      if (isPdf) {
        final uri = Uri.parse(signedUrl);
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }

      await showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680, maxHeight: 620),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppBar(
                  title: Text(name, overflow: TextOverflow.ellipsis),
                  automaticallyImplyLeading: false,
                  actions: [
                    IconButton(
                      tooltip: ctx.tRead('admin.teacher_open_browser_tooltip'),
                      icon: const Icon(Icons.open_in_new_rounded),
                      onPressed: () => launchUrl(
                        Uri.parse(signedUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => FullScreenImageViewer.show(
                      ctx,
                      imageProvider: NetworkImage(signedUrl),
                    ),
                    child: InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 5.0,
                      clipBehavior: Clip.none,
                      child: Image.network(
                        signedUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Center(
                          child: Text(
                            ctx.tRead('admin.teacher_image_load_error'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _handleReview(
    Map<String, dynamic> req, {
    required bool approve,
  }) async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          approve
              ? ctx.tRead('admin.teacher_approve_title')
              : ctx.tRead('admin.teacher_reject_title'),
        ),
        content: TextField(
          controller: noteController,
          decoration: InputDecoration(
            labelText: ctx.tRead('admin.teacher_note_label'),
            hintText: ctx.tRead('admin.teacher_note_hint'),
          ),
          maxLines: 2,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              approve
                  ? ctx.tRead('admin.teacher_approve_action')
                  : ctx.tRead('admin.teacher_reject_action'),
            ),
          ),
        ],
      ),
    );
    final note = noteController.text.trim();
    noteController.dispose();

    if (confirmed != true) return;

    try {
      await AuthService.reviewTeacherRequest(
        requestId: req['id'].toString(),
        approve: approve,
        note: note.isEmpty ? null : note,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approve
                  ? context.tRead('admin.teacher_approved_snack')
                  : context.tRead('admin.teacher_rejected_snack'),
            ),
            backgroundColor: approve ? const Color(0xFF2ECC71) : Colors.orange,
          ),
        );
      }
      await _loadRequests();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _handleRevoke(Map<String, dynamic> req) async {
    final targetUserId = req['user_id']?.toString();
    final targetName = req['full_name'] as String? ??
        context.tRead('admin.teacher_default_user');
    if (targetUserId == null || targetUserId.isEmpty) return;

    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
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
              decoration: InputDecoration(
                labelText: ctx.tRead('social_chat.revoke_teacher_reason_label'),
              ),
              maxLines: 2,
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

    if (confirmed != true) return;

    try {
      await AdminModerationService.revokeTeacherRole(
        userId: targetUserId,
        reason: reason,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.revoke_teacher_success', {
            'name': targetName,
          }),
        );
      }
      await _loadRequests();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filtered = _requests
        .where((r) => _filter == 'all' || r['status'] == _filter)
        .toList();
    const filterKeys = ['pending', 'approved', 'rejected'];
    final filterLabels = [
      context.t('admin.teacher_filter_pending'),
      context.t('admin.teacher_filter_approved'),
      context.t('admin.teacher_filter_rejected'),
    ];

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 10,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: AppTabBar(
                      labels: filterLabels,
                      selectedIndex: filterKeys.indexOf(_filter),
                      scrollable: false,
                      onChanged: (idx) =>
                          setState(() => _filter = filterKeys[idx]),
                    ),
                  ),
                  if (widget.embedded) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: context.t('common.refresh'),
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: _loadRequests,
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? NgenouErrorView(error: _error!, onRetry: _loadRequests)
                        : filtered.isEmpty
                            ? AppEmptyState(
                                icon: Icons.verified_user_outlined,
                                title: context.t('admin.teacher_empty_title'),
                                subtitle: context.t('admin.teacher_empty_sub'),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final req = filtered[index];
                                  final status = req['status'] as String? ?? '';
                                  final docPath =
                                      req['document_path'] as String?;
                                  final docName =
                                      req['document_name'] as String?;
                                  final subjects =
                                      req['subject_areas'] as String?;

                                  return AppCard(
                                    padding: const EdgeInsets.all(
                                      AppSpacing.md,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          req['full_name'] as String? ??
                                              context.t(
                                                'admin.teacher_default_user',
                                              ),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (subjects != null &&
                                          subjects.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          context.t(
                                            'admin.teacher_subjects_line',
                                            {'subjects': subjects},
                                          ),
                                          style: context.text.bodyMedium,
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Text(req['motivation'] as String? ?? ''),
                                      if (docPath != null &&
                                          docPath.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        OutlinedButton.icon(
                                          onPressed: () => _openDocument(req),
                                          icon: const Icon(
                                            Icons.attachment_rounded,
                                          ),
                                          label: Text(
                                            context.t(
                                              'admin.teacher_view_doc',
                                              {
                                                'name': docName ??
                                                    context.t(
                                                      'admin.teacher_default_file',
                                                    ),
                                              },
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (status == 'approved') ...[
                                        const SizedBox(height: 12),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: AppButton(
                                            label: context.t(
                                              'social_chat.revoke_teacher_action',
                                            ),
                                            icon: Icons.person_off_outlined,
                                            variant: AppButtonVariant.outlined,
                                            color: c.error,
                                            onPressed: () => _handleRevoke(req),
                                          ),
                                        ),
                                      ],
                                      if (status == 'pending') ...[
                                        const SizedBox(height: 12),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            OutlinedButton(
                                              onPressed: () => _handleReview(
                                                req,
                                                approve: false,
                                              ),
                                              child: Text(
                                                context.t(
                                                  'admin.teacher_reject_action',
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            FilledButton(
                                              onPressed: () => _handleReview(
                                                req,
                                                approve: true,
                                              ),
                                              child: Text(
                                                context.t(
                                                  'admin.teacher_approve_action',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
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
        title: Text(
          context.t('admin.teacher_page_title'),
          style: context.text.titleLarge,
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: context.t('common.refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadRequests,
          ),
        ],
      ),
      body: content,
    );
  }
}
