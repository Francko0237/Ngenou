import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/study_task.dart';
import '../../../core/models/task_priority.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/services/sync_service.dart';
import '../../../core/services/tutorial_service.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/tutorial_overlay.dart';
import 'task_format.dart';
import 'widgets/add_task_sheet.dart';
import 'widgets/task_action_sheet.dart';
import 'widgets/task_card.dart';

class TasksHubPage extends StatefulWidget {
  const TasksHubPage({super.key, this.openAddOnStart = false});

  /// Si `true`, ouvre automatiquement le sheet d'ajout de tâche au démarrage.
  /// Utilisé quand l'app est lancée depuis le widget "Ajouter une tâche" du bureau.
  final bool openAddOnStart;

  @override
  State<TasksHubPage> createState() => _TasksHubPageState();
}

class _TasksHubPageState extends State<TasksHubPage> {
  int _navIndex = 1;
  DateTime _selectedDay = TaskFormat.dateOnly(DateTime.now());
  final _searchCtrl = TextEditingController();
  String _historyFilter = 'all';

  List<StudyTask> _todayTasks = [];
  List<StudyTask> _historyTasks = [];
  bool _loadingToday = true;
  bool _loadingHistory = true;

  // Cache du groupement historique — recalculé uniquement lorsque _historyTasks change
  Map<String, List<StudyTask>>? _groupedCache;
  List<StudyTask>? _historyTasksForGroup;

  ScheduleProvider? _scheduleProvider;

  // Debounce de la recherche pour éviter des requêtes BDD à chaque frappe
  Timer? _searchDebounce;

  // ── Clés pour le tutoriel ──────────────────────────────────────────────────
  final GlobalKey _taskListKey = GlobalKey();
  final GlobalKey _dateChipsKey = GlobalKey();
  final GlobalKey _fabKey = GlobalKey();
  final GlobalKey _bottomNavKey = GlobalKey();

  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _scheduleProvider = context.read<ScheduleProvider>();
      _scheduleProvider!.addListener(_onScheduleUpdated);
      SyncService.instance.addListener(_onSyncDone);
      if (!_scheduleProvider!.isLoading) {
        await _scheduleProvider!.load();
      }
      await _reloadAll();
      // Ouvre le sheet d'ajout si demandé (depuis widget bureau)
      if (widget.openAddOnStart && mounted) {
        final newDate = await showAddTaskSheet(
          context,
          initialDate: _selectedDay,
        );
        if (newDate != null) await _afterTaskSaved(newDate);
      }
      _checkTutorial();
    });
  }

  Future<void> _checkTutorial() async {
    final show = await TutorialService.shouldShow('tasks_hub');
    if (show && mounted) setState(() => _showTutorial = true);
  }

  void _dismissTutorial() {
    if (mounted) setState(() => _showTutorial = false);
  }

  List<TutorialStep> _buildTutorialSteps() {
    return [
      TutorialStep(
        targetKey: _dateChipsKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        category: context.tRead('tutorials.tasks_cat_nav'),
        icon: Icons.calendar_today_rounded,
        title: context.tRead('tutorials.tasks_title_nav'),
        description: context.tRead('tutorials.tasks_desc_nav'),
        highlights: context.tRead('tutorials.tasks_hl_nav').split('|'),
      ),
      TutorialStep(
        targetKey: _taskListKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(12),
        category: context.tRead('tutorials.tasks_cat_list'),
        icon: Icons.checklist_rounded,
        title: context.tRead('tutorials.tasks_title_list'),
        description: context.tRead('tutorials.tasks_desc_list'),
        highlights: context.tRead('tutorials.tasks_hl_list').split('|'),
      ),
      TutorialStep(
        targetKey: _fabKey,
        spotShape: SpotShape.circle,
        spotRadius: 36,
        category: context.tRead('tutorials.tasks_cat_add'),
        icon: Icons.add_rounded,
        title: context.tRead('tutorials.tasks_title_add'),
        description: context.tRead('tutorials.tasks_desc_add'),
        highlights: context.tRead('tutorials.tasks_hl_add').split('|'),
      ),
      TutorialStep(
        targetKey: _bottomNavKey,
        spotShape: SpotShape.roundedRect,
        spotRadius: 12,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        category: context.tRead('tutorials.tasks_cat_hist'),
        icon: Icons.history_rounded,
        title: context.tRead('tutorials.tasks_title_hist'),
        description: context.tRead('tutorials.tasks_desc_hist'),
        highlights: context.tRead('tutorials.tasks_hl_hist').split('|'),
      ),
    ];
  }

  @override
  void dispose() {
    _scheduleProvider?.removeListener(_onScheduleUpdated);
    SyncService.instance.removeListener(_onSyncDone);
    _searchCtrl.dispose();
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSyncDone() {
    if (!SyncService.instance.isSyncing && mounted) {
      _scheduleProvider?.load();
      _reloadAll(silent: true);
    }
  }

  void _onScheduleUpdated() {
    if (!mounted || _scheduleProvider == null || _scheduleProvider!.isLoading) {
      return;
    }
    final mutationDate = _scheduleProvider!.lastTaskMutationAt;
    if (mutationDate != null &&
        !TaskFormat.isSameDay(mutationDate, _selectedDay)) {
      setState(() => _selectedDay = TaskFormat.dateOnly(mutationDate));
    }
    _reloadAll(silent: true);
  }

  DateTime get _today => TaskFormat.dateOnly(DateTime.now());

  Future<void> _reloadToday({bool silent = false}) async {
    if (!silent) setState(() => _loadingToday = true);
    final tasks = await context.read<ScheduleProvider>().getTasksForDate(
      _selectedDay,
    );
    final studyTasks = tasks
        .where((t) => t.isStudyActivity || t.isManual)
        .toList();
    if (mounted) {
      setState(() {
        _todayTasks = studyTasks;
        _loadingToday = false;
      });
    }
  }

  Future<void> _reloadHistory({bool silent = false}) async {
    if (!silent) setState(() => _loadingHistory = true);
    final filter = switch (_historyFilter) {
      'completed' => TaskHistoryFilter.completed,
      'cancelled' => TaskHistoryFilter.cancelled,
      _ => TaskHistoryFilter.all,
    };
    final tasks = await context.read<ScheduleProvider>().getTaskHistory(
      filter: filter,
      search: _searchCtrl.text,
      beforeDate: _today.subtract(const Duration(days: 1)),
    );
    final studyTasks = tasks
        .where((t) => t.isStudyActivity || t.isManual)
        .toList();
    if (mounted) {
      setState(() {
        _historyTasks = studyTasks;
        _groupedCache = null; // invalidate cache
        _loadingHistory = false;
      });
    }
  }

  Future<void> _reloadAll({bool silent = false}) async {
    await Future.wait([
      _reloadToday(silent: silent),
      // Charge l'historique uniquement si l'onglet est visible ou si pas encore chargé
      if (_navIndex == 0 || _loadingHistory) _reloadHistory(silent: silent),
    ]);
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      _reloadHistory();
    });
  }

  Future<void> _afterTaskSaved(DateTime? newDate) async {
    if (newDate != null &&
        !TaskFormat.isSameDay(newDate, _selectedDay) &&
        mounted) {
      setState(() => _selectedDay = TaskFormat.dateOnly(newDate));
    }
    await _reloadAll(silent: true);
  }

  Future<void> _selectDay(DateTime day) async {
    setState(() => _selectedDay = day);
    await _reloadToday();
  }

  // Groupement mémoïsé : on recalcule uniquement si la liste a changé
  Map<String, List<StudyTask>> get _grouped {
    if (!identical(_historyTasksForGroup, _historyTasks) ||
        _groupedCache == null) {
      _historyTasksForGroup = _historyTasks;
      final m = <String, List<StudyTask>>{};
      for (final t in _historyTasks) {
        m.putIfAbsent(TaskFormat.longDate(t.scheduledAt), () => []).add(t);
      }
      _groupedCache = m;
    }
    return _groupedCache!;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDesktop = context.isDesktop;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(
                    Icons.calendar_today,
                    color: c.onPrimary,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  context.t('tasks.page_title'),
                  style: context.text.titleLarge,
                ),
              ],
            ),
            backgroundColor: c.background,
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
            bottom: isDesktop
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(1),
                    child: Divider(height: 1, color: c.divider),
                  )
                : null,
          ),
          floatingActionButton: !isDesktop && _navIndex == 1
              ? FloatingActionButton(
                  key: _fabKey,
                  backgroundColor: c.primary,
                  foregroundColor: c.onPrimary,
                  onPressed: () async {
                    final newDate = await showAddTaskSheet(
                      context,
                      initialDate: _selectedDay,
                    );
                    if (newDate != null) await _afterTaskSaved(newDate);
                  },
                  child: const Icon(Icons.add),
                )
              : null,
          body: isDesktop
              ? _buildDesktopBody(context)
              : Column(
                  children: [
                    Expanded(
                      child: IndexedStack(
                        index: _navIndex,
                        children: [_buildHistoryTab(), _buildTodayTab()],
                      ),
                    ),
                  ],
                ),
          bottomNavigationBar: isDesktop
              ? null
              : NavigationBar(
                  key: _bottomNavKey,
                  selectedIndex: _navIndex,
                  onDestinationSelected: (i) {
                    setState(() => _navIndex = i);
                    if (i == 0 && _historyTasks.isEmpty && !_loadingHistory) {
                      _reloadHistory();
                    }
                  },
                  destinations: [
                    NavigationDestination(
                      icon: const Icon(Icons.history_rounded),
                      label: context.t('tasks.history_tab'),
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.today_rounded),
                      label: context.t('tasks.recent_tab'),
                    ),
                  ],
                ),
        ),
        // ── Tutoriel interactif ────────────────────────────────────────────────
        if (_showTutorial)
          TutorialOverlay(
            tutorialId: 'tasks_hub',
            steps: _buildTutorialSteps(),
            onDone: _dismissTutorial,
          ),
      ],
    );
  }

  Widget _buildDesktopBody(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final done = _todayTasks
        .where((t) => t.status == TaskStatus.completed)
        .length;
    final total = _todayTasks.length;
    final progress = total > 0 ? done / total : 0.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Barre latérale gauche ─────────────────────────────────────────────
        Container(
          width: 268,
          decoration: BoxDecoration(
            color: c.cardSurface.withValues(alpha: isDark ? 0.55 : 0.7),
            border: Border(right: BorderSide(color: c.divider)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppButton(
                  key: _fabKey,
                  label: context.t('tasks.new_task_btn'),
                  icon: Icons.add_rounded,
                  fullWidth: true,
                  onPressed: () async {
                    final newDate = await showAddTaskSheet(
                      context,
                      initialDate: _selectedDay,
                    );
                    if (newDate != null) await _afterTaskSaved(newDate);
                  },
                ),
                const SizedBox(height: 20),
                Column(
                  key: _bottomNavKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildDesktopTabBtn(
                      context: context,
                      icon: Icons.today_outlined,
                      activeIcon: Icons.today_rounded,
                      label: context.t('tasks.recent_tab'),
                      active: _navIndex == 1,
                      onTap: () => setState(() => _navIndex = 1),
                    ),
                    const SizedBox(height: 4),
                    _buildDesktopTabBtn(
                      context: context,
                      icon: Icons.history_outlined,
                      activeIcon: Icons.history_rounded,
                      label: context.t('tasks.history_tab'),
                      active: _navIndex == 0,
                      onTap: () {
                        setState(() => _navIndex = 0);
                        if (_historyTasks.isEmpty && !_loadingHistory) {
                          _reloadHistory();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.t('tasks.day_progress'),
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '$done / $total',
                            style: context.text.headlineSmall?.copyWith(
                              color: c.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${(progress * 100).round()}%',
                            style: context.text.labelSmall?.copyWith(
                              color: c.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress.clamp(0.0, 1.0),
                          minHeight: 7,
                          backgroundColor: c.subtleSurface,
                          color: progress >= 1.0 && total > 0
                              ? c.success
                              : c.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Contenu principal centré ──────────────────────────────────────────
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: _navIndex == 0
                  ? _buildHistoryTab()
                  : _buildDesktopTodayTab(context),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopTabBtn({
    required BuildContext context,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return AnimatedContainer(
      duration: AppDurations.fast,
      decoration: BoxDecoration(
        color: active ? c.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: AppDurations.fast,
                  width: 3.5,
                  height: active ? 20 : 0,
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                SizedBox(width: active ? 10 : 13.5),
                Icon(
                  active ? activeIcon : icon,
                  size: 19,
                  color: active ? c.primary : c.textSecondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyMedium?.copyWith(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? c.primary : c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopTodayTab(BuildContext context) {
    final c = context.colors;
    final done = _todayTasks
        .where((t) => t.status == TaskStatus.completed)
        .length;
    final pending = _todayTasks.where((t) => t.isPending).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await context.read<ScheduleProvider>().load();
        await _reloadToday();
      },
      child: SingleChildScrollView(
        key: _taskListKey,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(28, 22, 28, 56),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              TaskFormat.longDate(_selectedDay),
              style: context.text.bodySmall?.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              key: _dateChipsKey,
              padding: const EdgeInsets.only(bottom: 20),
              child: Row(
                children: [
                  _DateChip(
                    label: context.t('tasks.yesterday'),
                    sub: TaskFormat.shortDate(
                      _today.subtract(const Duration(days: 1)),
                    ),
                    selected: TaskFormat.isSameDay(
                      _selectedDay,
                      _today.subtract(const Duration(days: 1)),
                    ),
                    onTap: () =>
                        _selectDay(_today.subtract(const Duration(days: 1))),
                  ),
                  const SizedBox(width: 12),
                  _DateChip(
                    label: context.t('tasks.today_short'),
                    sub: TaskFormat.shortDate(_today),
                    selected: TaskFormat.isSameDay(_selectedDay, _today),
                    onTap: () => _selectDay(_today),
                  ),
                  const SizedBox(width: 12),
                  _DateChip(
                    label: context.t('tasks.tomorrow'),
                    sub: TaskFormat.shortDate(
                      _today.add(const Duration(days: 1)),
                    ),
                    selected: TaskFormat.isSameDay(
                      _selectedDay,
                      _today.add(const Duration(days: 1)),
                    ),
                    onTap: () =>
                        _selectDay(_today.add(const Duration(days: 1))),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Text(
                  context.t('tasks.count', {'count': '${_todayTasks.length}'}),
                  style: context.text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  '$done / ${_todayTasks.length}',
                  style: context.text.titleSmall?.copyWith(
                    color: c.success,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_loadingToday)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_todayTasks.isEmpty)
              AppEmptyState(
                icon: Icons.task_alt_rounded,
                title: context.t('tasks.empty_day_title'),
                subtitle: context.t('tasks.empty_day_sub'),
                actionLabel: context.t('tasks.add_task'),
                onAction: () async {
                  final newDate = await showAddTaskSheet(
                    context,
                    initialDate: _selectedDay,
                  );
                  if (newDate != null) await _afterTaskSaved(newDate);
                },
              )
            else
              Column(
                children: [
                  for (var i = 0; i < _todayTasks.length; i += 2)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TaskCard(
                            key: ValueKey(
                              'desk_${_todayTasks[i].id}_${_todayTasks[i].scheduledAt.toIso8601String()}',
                            ),
                            task: _todayTasks[i],
                            onTap: () async {
                              final changed = await showTaskActionSheet(
                                context,
                                _todayTasks[i],
                              );
                              if (changed) await _reloadAll(silent: true);
                            },
                            onChecked: _todayTasks[i].isPending
                                ? (_) => context
                                      .read<ScheduleProvider>()
                                      .completeTask(_todayTasks[i].id)
                                : null,
                          ),
                        ),
                        const SizedBox(width: 14),
                        if (i + 1 < _todayTasks.length)
                          Expanded(
                            child: TaskCard(
                              key: ValueKey(
                                'desk_${_todayTasks[i + 1].id}_${_todayTasks[i + 1].scheduledAt.toIso8601String()}',
                              ),
                              task: _todayTasks[i + 1],
                              onTap: () async {
                                final changed = await showTaskActionSheet(
                                  context,
                                  _todayTasks[i + 1],
                                );
                                if (changed) await _reloadAll(silent: true);
                              },
                              onChecked: _todayTasks[i + 1].isPending
                                  ? (_) => context
                                        .read<ScheduleProvider>()
                                        .completeTask(_todayTasks[i + 1].id)
                                  : null,
                            ),
                          )
                        else
                          const Expanded(child: SizedBox.shrink()),
                      ],
                    ),
                ],
              ),
            if (!_loadingToday && pending.isEmpty && _todayTasks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  context.t('tasks.all_done_msg'),
                  style: context.text.bodyMedium,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTodayTab() {
    final c = context.colors;
    final done = _todayTasks
        .where((t) => t.status == TaskStatus.completed)
        .length;
    final pending = _todayTasks.where((t) => t.isPending).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await context.read<ScheduleProvider>().load();
        await _reloadToday();
      },
      child: ListView.builder(
        key: _taskListKey,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        // Calcul du nombre d'items pour la liste virtualisée
        itemCount: _loadingToday
            ? 5 // header + chips + compteur + loader
            : (5 +
                  _todayTasks.length +
                  (pending.isEmpty && _todayTasks.isNotEmpty ? 1 : 0)),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                TaskFormat.longDate(_selectedDay),
                style: context.text.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }
          if (index == 1) {
            return Padding(
              key: _dateChipsKey,
              padding: const EdgeInsets.only(bottom: 18),
              child: Row(
                children: [
                  _DateChip(
                    label: context.t('tasks.yesterday'),
                    sub: TaskFormat.shortDate(
                      _today.subtract(const Duration(days: 1)),
                    ),
                    selected: TaskFormat.isSameDay(
                      _selectedDay,
                      _today.subtract(const Duration(days: 1)),
                    ),
                    onTap: () =>
                        _selectDay(_today.subtract(const Duration(days: 1))),
                  ),
                  const SizedBox(width: 10),
                  _DateChip(
                    label: context.t('tasks.today_short'),
                    sub: TaskFormat.shortDate(_today),
                    selected: TaskFormat.isSameDay(_selectedDay, _today),
                    onTap: () => _selectDay(_today),
                  ),
                  const SizedBox(width: 10),
                  _DateChip(
                    label: context.t('tasks.tomorrow'),
                    sub: TaskFormat.shortDate(
                      _today.add(const Duration(days: 1)),
                    ),
                    selected: TaskFormat.isSameDay(
                      _selectedDay,
                      _today.add(const Duration(days: 1)),
                    ),
                    onTap: () =>
                        _selectDay(_today.add(const Duration(days: 1))),
                  ),
                ],
              ),
            );
          }
          if (index == 2) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Text(
                    context.t('tasks.count', {'count': '${_todayTasks.length}'}),
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$done/${_todayTasks.length}',
                    style: context.text.titleSmall?.copyWith(
                      color: c.success,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            );
          }
          if (index == 3) {
            if (_loadingToday) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (_todayTasks.isEmpty) {
              return AppEmptyState(
                icon: Icons.task_alt_rounded,
                title: context.t('tasks.empty_day_title'),
                subtitle: context.t('tasks.empty_day_sub'),
                actionLabel: context.t('tasks.add_task'),
                onAction: () async {
                  final newDate = await showAddTaskSheet(
                    context,
                    initialDate: _selectedDay,
                  );
                  if (newDate != null) await _afterTaskSaved(newDate);
                },
              );
            }
            return const SizedBox.shrink();
          }
          // Items de tâche (index 4+)
          final taskIdx = index - 4;
          if (taskIdx < _todayTasks.length) {
            final task = _todayTasks[taskIdx];
            return TaskCard(
              key: ValueKey('${task.id}_${task.scheduledAt.toIso8601String()}'),
              task: task,
              onTap: () async {
                final changed = await showTaskActionSheet(context, task);
                if (changed) await _reloadAll(silent: true);
              },
              onChecked: task.isPending
                  ? (_) =>
                        context.read<ScheduleProvider>().completeTask(task.id)
                  : null,
            );
          }
          // Dernier item : message "tout terminé"
          if (!_loadingToday && pending.isEmpty && _todayTasks.isNotEmpty) {
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.t('tasks.all_done_msg'),
                style: context.text.bodyMedium,
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildHistoryTab() {
    final c = context.colors;
    final grouped = _grouped;
    final groupKeys = grouped.keys.toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.t('tasks.history_subtitle'),
                style: context.text.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 10),
              AppTextField(
                controller: _searchCtrl,
                onChanged: _onSearchChanged, // debounced
                hintText: context.t('tasks.search_hint'),
                prefixIcon: Icons.search_rounded,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              _FilterTab(
                label: context.t('tasks.filter_all'),
                selected: _historyFilter == 'all',
                onTap: () async {
                  setState(() => _historyFilter = 'all');
                  await _reloadHistory();
                },
              ),
              _FilterTab(
                label: context.t('tasks.filter_completed'),
                selected: _historyFilter == 'completed',
                onTap: () async {
                  setState(() => _historyFilter = 'completed');
                  await _reloadHistory();
                },
              ),
              _FilterTab(
                label: context.t('tasks.filter_cancelled'),
                selected: _historyFilter == 'cancelled',
                onTap: () async {
                  setState(() => _historyFilter = 'cancelled');
                  await _reloadHistory();
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: _loadingHistory
              ? const Center(child: CircularProgressIndicator())
              : _historyTasks.isEmpty
              ? AppEmptyState(
                  icon: Icons.history_rounded,
                  title: context.t('tasks.empty_history_title'),
                  subtitle: context.t('tasks.empty_history_sub'),
                )
              : RefreshIndicator(
                  onRefresh: () async {
                    await context.read<ScheduleProvider>().load();
                    await _reloadHistory();
                  },
                  child: ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    itemCount: groupKeys.length,
                    itemBuilder: (context, index) {
                      final dateLabel = groupKeys[index];
                      final dayTasks = grouped[dateLabel]!;
                      return _HistoryGroup(
                        key: ValueKey(dateLabel),
                        dateLabel: dateLabel,
                        tasks: dayTasks,
                        onTaskTap: (task) async {
                          final changed = await showTaskActionSheet(
                            context,
                            task,
                          );
                          if (changed) await _reloadAll(silent: true);
                        },
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

/// Widget extrait pour éviter des rebuilds en cascade sur les groupes de l'historique
class _HistoryGroup extends StatelessWidget {
  final String dateLabel;
  final List<StudyTask> tasks;
  final Future<void> Function(StudyTask) onTaskTap;

  const _HistoryGroup({
    super.key,
    required this.dateLabel,
    required this.tasks,
    required this.onTaskTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10, top: 8),
          child: Text(
            dateLabel,
            style: context.text.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: context.colors.textSecondary,
            ),
          ),
        ),
        ...tasks.map(
          (task) => TaskCard(
            key: ValueKey('${task.id}_${task.scheduledAt.toIso8601String()}'),
            task: task,
            onTap: () => onTaskTap(task),
          ),
        ),
      ],
    );
  }
}

class _DateChip extends StatelessWidget {
  final String label;
  final String sub;
  final bool selected;
  final VoidCallback onTap;

  const _DateChip({
    required this.label,
    required this.sub,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.bubble),
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? c.primary : c.cardSurface,
            borderRadius: BorderRadius.circular(AppRadius.button),
            border: Border.all(color: selected ? c.primary : c.border),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: c.primary.withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              Text(
                label,
                style: context.text.titleSmall?.copyWith(
                  color: selected ? c.onPrimary : c.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                style: context.text.bodySmall?.copyWith(
                  fontSize: 12,
                  color: selected
                      ? c.onPrimary.withValues(alpha: 0.7)
                      : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(right: 18),
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Text(
              label,
              style: context.text.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: selected ? c.primary : c.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              height: 3,
              width: 36,
              decoration: BoxDecoration(
                color: selected ? c.primary : c.primary.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
