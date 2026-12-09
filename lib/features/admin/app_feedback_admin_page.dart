import 'package:material_ui/material_ui.dart';
import '../../core/services/app_feedback_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';

class AppFeedbackAdminPage extends StatefulWidget {
  const AppFeedbackAdminPage({super.key});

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

  String _categoryLabel(String cat) {
    return switch (cat) {
      'ui_ux' => 'Design & UX',
      'feature' => 'Nouvelle idée',
      'bug' => 'Bug',
      'performance' => 'Performance',
      _ => 'Général',
    };
  }

  (String, Color) _statusStyle(String status) {
    return switch (status) {
      'reviewed' => ('Examiné', const Color(0xFF3498DB)),
      'planned' => ('Planifié', const Color(0xFF8B5CF6)),
      'resolved' => ('Résolu', const Color(0xFF2ECC71)),
      _ => ('Nouveau', const Color(0xFFF59E0B)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;

    final filtered = _filter == 'all'
        ? _items
        : _items.where((i) => i.status == _filter).toList();

    final avgRating = _items.isEmpty
        ? 0.0
        : _items.fold<int>(0, (s, i) => s + i.rating) / _items.length;

    const filterKeys = ['all', 'new', 'reviewed', 'planned', 'resolved'];
    const filterLabels = ['Tous', 'Nouveaux', 'Examinés', 'Planifiés', 'Résolus'];

    return Scaffold(
      backgroundColor: ngenouBgColor(isDark),
      appBar: AppBar(
        title: const Text(
          'Avis & Satisfaction',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: Column(
        children: [
          if (!_loading && _items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: NgenouCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.star_rounded,
                        color: Color(0xFFF59E0B),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${avgRating.toStringAsFixed(1)} / 5',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Basé sur ${_items.length} avis utilisateur${_items.length > 1 ? 's' : ''}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: NgenouPillTabs(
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
                ? const NgenouEmptyState(
                    icon: Icons.rate_review_outlined,
                    title: 'Aucun avis dans ce filtre',
                    subtitle:
                        'Les avis et notes de satisfaction envoyés par les utilisateurs apparaîtront ici.',
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, idx) {
                        final item = filtered[idx];
                        final (stLabel, stColor) = _statusStyle(item.status);
                        final d = item.createdAt.toLocal();
                        final dateStr =
                            '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

                        return NgenouCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item.username,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: stColor.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      stLabel,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: stColor,
                                      ),
                                    ),
                                  ),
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
                                      color: const Color(0xFFF59E0B),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primary.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      _categoryLabel(item.category),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: primary,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${item.appPlatform.toUpperCase()} • $dateStr',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                              if (item.comment.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  item.comment,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    height: 1.4,
                                  ),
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
                                      child: const Text('Examiné'),
                                    ),
                                  if (item.status != 'planned')
                                    OutlinedButton(
                                      onPressed: () =>
                                          _setStatus(item, 'planned'),
                                      child: const Text('Planifié'),
                                    ),
                                  if (item.status != 'resolved')
                                    FilledButton.tonal(
                                      onPressed: () =>
                                          _setStatus(item, 'resolved'),
                                      child: const Text('Résolu'),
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
    );
  }
}
