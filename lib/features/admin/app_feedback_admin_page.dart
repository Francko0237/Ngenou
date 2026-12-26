import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/app_feedback_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';

class AppFeedbackAdminPage extends StatefulWidget {
  final bool embedded;
  const AppFeedbackAdminPage({super.key, this.embedded = false});

  @override
  State<AppFeedbackAdminPage> createState() => _AppFeedbackAdminPageState();
}

class _AppFeedbackAdminPageState extends State<AppFeedbackAdminPage> {
  bool _loading = true;
  String _filter = 'all';
  List<AppFeedbackItem> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await AppFeedbackService.fetchAllFeedback();
      if (mounted) {
        setState(() {
          _items = list;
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

  Future<void> _setStatus(AppFeedbackItem item, String status) async {
    try {
      await AppFeedbackService.updateStatus(id: item.id, status: status);
      await _load();
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  String _categoryLabel(BuildContext context, String cat) {
    return switch (cat) {
      'ui_ux' => context.t('admin.feedback_cat_ui'),
      'feature' => context.t('admin.feedback_cat_feature'),
      'bug' => context.t('admin.feedback_cat_bug'),
      'performance' => context.t('admin.feedback_cat_perf'),
      _ => context.t('admin.feedback_cat_general'),
    };
  }

  (String, AppSemanticTone) _statusStyle(BuildContext context, String status) {
    return switch (status) {
      'reviewed' => (
        context.t('admin.feedback_status_reviewed'),
        AppSemanticTone.info,
      ),
      'planned' => (
        context.t('admin.feedback_status_planned'),
        AppSemanticTone.primary,
      ),
      'resolved' => (
        context.t('admin.feedback_status_resolved'),
        AppSemanticTone.success,
      ),
      _ => (
        context.t('admin.feedback_status_new'),
        AppSemanticTone.warning,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    final filtered = _filter == 'all'
        ? _items
        : _items.where((i) => i.status == _filter).toList();

    final avgRating = _items.isEmpty
        ? 0.0
        : _items.fold<int>(0, (s, i) => s + i.rating) / _items.length;

    const filterKeys = ['all', 'new', 'reviewed', 'planned', 'resolved'];
    final filterLabels = [
      context.t('admin.feedback_filter_all'),
      context.t('admin.feedback_filter_new'),
      context.t('admin.feedback_filter_reviewed'),
      context.t('admin.feedback_filter_planned'),
      context.t('admin.feedback_filter_resolved'),
    ];

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          children: [
            if (!_loading && _items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: c.warning.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              AppRadius.button,
                            ),
                          ),
                          child: Icon(
                            Icons.star_rounded,
                            color: c.warning,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${avgRating.toStringAsFixed(1)} / 5',
                              style: context.text.titleLarge,
                            ),
                            Text(
                              _items.length == 1
                                  ? context.t('admin.feedback_based_on_one')
                                  : context.t(
                                      'admin.feedback_based_on_many',
                                      {'count': '${_items.length}'},
                                    ),
                              style: context.text.bodySmall,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: AppTabBar(
                  labels: filterLabels,
                  selectedIndex: filterKeys.indexOf(_filter),
                  scrollable: true,
                  onChanged: (idx) => setState(() => _filter = filterKeys[idx]),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                    ? AppEmptyState(
                        icon: Icons.rate_review_outlined,
                        title: context.t('admin.feedback_empty_title'),
                        subtitle: context.t('admin.feedback_empty_sub'),
                      )
                    : RefreshIndicator(
                        color: c.primary,
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, idx) {
                            final item = filtered[idx];
                            final (stLabel, stTone) = _statusStyle(
                              context,
                              item.status,
                            );
                            final d = item.createdAt.toLocal();
                            final dateStr =
                                '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

                            return AppCard(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.username,
                                          style: context.text.titleSmall,
                                        ),
                                      ),
                                      AppBadge(label: stLabel, tone: stTone),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      ...List.generate(
                                        5,
                                        (i) => Icon(
                                          i < item.rating
                                              ? Icons.star_rounded
                                              : Icons.star_outline_rounded,
                                          size: 18,
                                          color: c.warning,
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      AppBadge(
                                        label: _categoryLabel(
                                          context,
                                          item.category,
                                        ),
                                        tone: AppSemanticTone.primary,
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${item.appPlatform.toUpperCase()} • $dateStr',
                                        style: context.text.bodySmall,
                                      ),
                                    ],
                                  ),
                                  if (item.comment.isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    Text(
                                      item.comment,
                                      style: context.text.bodyLarge,
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if (item.status != 'reviewed')
                                        OutlinedButton(
                                          onPressed: () =>
                                              _setStatus(item, 'reviewed'),
                                          child: Text(
                                            context.t(
                                              'admin.feedback_status_reviewed',
                                            ),
                                          ),
                                        ),
                                      if (item.status != 'planned')
                                        OutlinedButton(
                                          onPressed: () =>
                                              _setStatus(item, 'planned'),
                                          child: Text(
                                            context.t(
                                              'admin.feedback_status_planned',
                                            ),
                                          ),
                                        ),
                                      if (item.status != 'resolved')
                                        FilledButton.tonal(
                                          onPressed: () =>
                                              _setStatus(item, 'resolved'),
                                          child: Text(
                                            context.t(
                                              'admin.feedback_status_resolved',
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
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
        title: Text(
          context.t('admin.feedback_title'),
          style: context.text.titleLarge,
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: content,
    );
  }
}
