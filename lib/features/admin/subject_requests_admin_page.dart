import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/custom_course_package.dart';
import '../../core/services/catalog_subjects_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';

class SubjectRequestsAdminPage extends StatefulWidget {
  final bool embedded;
  final String? focusRequestId;

  const SubjectRequestsAdminPage({
    super.key,
    this.embedded = false,
    this.focusRequestId,
  });

  @override
  State<SubjectRequestsAdminPage> createState() =>
      _SubjectRequestsAdminPageState();
}

class _SubjectRequestsAdminPageState extends State<SubjectRequestsAdminPage> {
  bool _loading = true;
  Object? _error;
  List<CatalogSubjectRequest> _requests = [];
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
      final rows = await CatalogSubjectsService.fetchRequestsForAdmin();
      if (!mounted) return;
      String nextFilter = _filter;
      if (widget.focusRequestId != null && widget.focusRequestId!.isNotEmpty) {
        final match = rows.where((r) => r.id == widget.focusRequestId);
        if (match.isNotEmpty) {
          nextFilter = match.first.status;
        }
      }
      setState(() {
        _requests = rows;
        _filter = nextFilter;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  Future<void> _openApproveDialog(CatalogSubjectRequest req) async {
    final nameCtrl = TextEditingController(text: req.subjectName);
    final noteCtrl = TextEditingController();
    final selectedClasses = Set<String>.from(req.requestedClasses);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text(ctx.tRead('subject_req.approve_dialog_title')),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ctx.tRead('subject_req.requested_by', {
                        'name': req.requesterName,
                      }),
                      style: ctx.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: ctx.tRead('subject_req.final_name_label'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      ctx.tRead('subject_req.classes_label', {
                        'count': '${selectedClasses.length}',
                      }),
                      style: ctx.text.labelMedium?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final entry
                        in CatalogTaxonomy.classesByLevel.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 4),
                        child: Text(
                          _levelLabel(ctx, entry.key),
                          style: ctx.text.labelSmall?.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: entry.value.map((cls) {
                          final sel = selectedClasses.contains(cls);
                          return FilterChip(
                            label: Text(cls),
                            selected: sel,
                            onSelected: (v) {
                              setDlg(() {
                                if (v) {
                                  selectedClasses.add(cls);
                                } else {
                                  selectedClasses.remove(cls);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 14),
                    TextField(
                      controller: noteCtrl,
                      decoration: InputDecoration(
                        labelText: ctx.tRead('subject_req.admin_note_label'),
                        hintText: ctx.tRead('subject_req.admin_note_hint'),
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(ctx.tRead('common.cancel')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.success,
                  foregroundColor: c.onPrimary,
                ),
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty ||
                      selectedClasses.isEmpty) {
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(ctx.tRead('subject_req.confirm_approve')),
              ),
            ],
          ),
        );
      },
    );

    final finalName = nameCtrl.text.trim();
    final note = noteCtrl.text.trim();
    nameCtrl.dispose();
    noteCtrl.dispose();

    if (confirmed != true || !mounted) return;

    try {
      await CatalogSubjectsService.reviewRequest(
        requestId: req.id,
        approve: true,
        finalName: finalName,
        finalClasses: selectedClasses.toList(),
        note: note.isEmpty ? null : note,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('subject_req.approved_snack', {'name': finalName}),
        );
      }
      await _loadRequests();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _openRejectDialog(CatalogSubjectRequest req) async {
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final c = ctx.colors;
        return AlertDialog(
          title: Text(ctx.tRead('subject_req.reject_dialog_title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ctx.tRead('subject_req.reject_dialog_body', {
                  'subject': req.subjectName,
                  'name': req.requesterName,
                }),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: InputDecoration(
                  labelText: ctx.tRead('subject_req.reject_reason_label'),
                  hintText: ctx.tRead('subject_req.reject_reason_hint'),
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
                backgroundColor: c.error,
                foregroundColor: c.onPrimary,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tRead('subject_req.confirm_reject')),
            ),
          ],
        );
      },
    );

    final note = noteCtrl.text.trim();
    noteCtrl.dispose();

    if (confirmed != true || !mounted) return;

    try {
      await CatalogSubjectsService.reviewRequest(
        requestId: req.id,
        approve: false,
        note: note.isEmpty ? null : note,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('subject_req.rejected_snack', {
            'name': req.subjectName,
          }),
        );
      }
      await _loadRequests();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  String _levelLabel(BuildContext context, String level) => switch (level) {
    'primaire' => context.tRead('catalog_ui.level_primary'),
    'superieur' => context.tRead('catalog_ui.level_higher'),
    _ => context.tRead('catalog_ui.level_secondary'),
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filtered = _requests
        .where((r) => r.status == _filter)
        .toList();
    const filterKeys = ['pending', 'approved', 'rejected'];
    final filterLabels = [
      context.t('subject_req.tab_pending'),
      context.t('subject_req.tab_approved'),
      context.t('subject_req.tab_rejected'),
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
                      icon: Icons.category_outlined,
                      title: context.t('subject_req.empty_title'),
                      subtitle: context.t('subject_req.empty_sub'),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadRequests,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final req = filtered[index];
                          final isFocused =
                              widget.focusRequestId != null &&
                              widget.focusRequestId == req.id;
                          final accent = CustomCoursePackage.colorFromHex(
                            req.colorHex,
                          );
                          final icon = CustomCoursePackage.iconFromKey(
                            req.iconKey,
                          );

                          return AppCard(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            highlightColor: isFocused ? c.primary : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: accent.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(icon, color: accent, size: 22),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  req.subjectName,
                                                  style: context
                                                      .text
                                                      .titleMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: c.textPrimary,
                                                      ),
                                                ),
                                              ),
                                              AppBadge(
                                                label: req.isMultiClass
                                                    ? context.t(
                                                        'subject_req.multi_class_badge',
                                                      )
                                                    : context.t(
                                                        'subject_req.single_class_badge',
                                                      ),
                                                tone: req.isMultiClass
                                                    ? AppSemanticTone.info
                                                    : AppSemanticTone.neutral,
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            context.t(
                                              'subject_req.requested_by',
                                              {'name': req.requesterName},
                                            ),
                                            style: context.text.bodySmall
                                                ?.copyWith(
                                                  color: c.textSecondary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (req.description.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    req.description,
                                    style: context.text.bodyMedium?.copyWith(
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: req.requestedClasses
                                      .map(
                                        (cls) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: c.subtleSurface,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(color: c.border),
                                          ),
                                          child: Text(
                                            cls,
                                            style: context.text.labelSmall
                                                ?.copyWith(
                                                  color: c.textPrimary,
                                                ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                                if (req.reviewNote != null &&
                                    req.reviewNote!.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: c.subtleSurface,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      req.reviewNote!,
                                      style: context.text.bodySmall?.copyWith(
                                        color: c.textSecondary,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                                ],
                                if (req.status == 'pending') ...[
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      OutlinedButton(
                                        onPressed: () =>
                                            _openRejectDialog(req),
                                        child: Text(
                                          context.t('subject_req.reject_btn'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      FilledButton.icon(
                                        onPressed: () =>
                                            _openApproveDialog(req),
                                        icon: const Icon(
                                          Icons.verified_rounded,
                                          size: 16,
                                        ),
                                        label: Text(
                                          context.t(
                                            'subject_req.verify_approve_btn',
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
            ),
          ],
        ),
      ),
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(context.t('subject_req.page_title')),
        backgroundColor: c.background,
        elevation: 0,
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
