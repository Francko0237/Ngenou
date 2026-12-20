import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/schedule_activity_type.dart';
import '../../../core/models/study_schedule.dart';
import '../../../core/models/study_task.dart';
import '../../../core/providers/locale_provider.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/utils/error_formatter.dart';
import '../../../core/utils/schedule_language_detector.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_chip.dart';
import '../tasks/task_format.dart';
import 'schedule_wizard_page.dart';

class ScheduleDetailPage extends StatefulWidget {
  final StudySchedule schedule;

  const ScheduleDetailPage({super.key, required this.schedule});

  @override
  State<ScheduleDetailPage> createState() => _ScheduleDetailPageState();
}

class _ScheduleDetailPageState extends State<ScheduleDetailPage> {
  List<StudyTask> _tasks = [];
  bool _loading = true;
  bool _exportingPdf = false;
  late StudySchedule _schedule;
  ScheduleProvider? _scheduleProvider;

  // ScrollController pour bloquer le scroll pendant le pinch mobile sur une grille
  final ScrollController _listScrollController = ScrollController();
  bool _tableGestureLocked = false;

  // État UI : semaine active (PC) & mode d'affichage mobile (Jour / Grille)
  int _selectedWeekIndex = 0;
  bool _mobileGridMode = false;

  // Cache des jours de la période
  List<DateTime>? _daysCache;
  StudySchedule? _scheduleForCache;

  // Cache du mapping jour → tâches
  Map<String, List<StudyTask>>? _tasksByDay;
  List<StudyTask>? _tasksForCache;

  @override
  void initState() {
    super.initState();
    _schedule = widget.schedule;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _scheduleProvider = context.read<ScheduleProvider>();
      _scheduleProvider!.addListener(_onScheduleUpdated);
      await _load();
    });
  }

  @override
  void dispose() {
    _scheduleProvider?.removeListener(_onScheduleUpdated);
    _listScrollController.dispose();
    super.dispose();
  }

  void _onScheduleUpdated() {
    if (!mounted || _scheduleProvider == null || _scheduleProvider!.isLoading) {
      return;
    }
    _load();
  }

  Future<void> _openEdit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ScheduleWizardPage(scheduleToEdit: _schedule),
      ),
    );
    if (!mounted || changed != true) return;
    final provider = context.read<ScheduleProvider>();
    await provider.load();
    if (!mounted) return;
    final updated = await provider.getScheduleById(_schedule.id);
    if (updated != null && mounted) {
      setState(() => _schedule = updated);
      await _load();
    }
  }

  Future<void> _load() async {
    final tasks = await context.read<ScheduleProvider>().getTasksForSchedule(
      _schedule.id,
    );
    if (mounted) {
      setState(() {
        _tasks = tasks;
        _loading = false;
      });
    }
  }

  // Clé normalisée YYYY-MM-DD insensible aux heures et fuseaux
  static String _dateKey(DateTime d) {
    final local = d.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  // Getter mémoïsé : liste de tous les jours de la période (englobant toutes les tâches)
  List<DateTime> get _daysInPeriod {
    if (!identical(_scheduleForCache, _schedule) || _daysCache == null) {
      _scheduleForCache = _schedule;
      final days = <DateTime>[];
      var start = StudySchedule.dateOnly(_schedule.periodStart.toLocal());
      var end = StudySchedule.dateOnly(_schedule.periodEnd.toLocal());

      for (final t in _tasks) {
        final tDate = StudySchedule.dateOnly(t.scheduledAt.toLocal());
        if (tDate.isBefore(start)) start = tDate;
        if (tDate.isAfter(end)) end = tDate;
      }

      var current = start;
      while (!current.isAfter(end)) {
        days.add(current);
        current = DateTime(current.year, current.month, current.day + 1);
      }
      _daysCache = days;
    }
    return _daysCache!;
  }

  // Découpage en semaines ISO (Lundi → Dimanche)
  List<List<DateTime>> get _weeksInPeriod {
    final days = _daysInPeriod;
    if (days.isEmpty) return [];

    final firstDay = days.first;
    final mondayOffset = firstDay.weekday - 1;
    final monday = DateTime(
      firstDay.year,
      firstDay.month,
      firstDay.day - mondayOffset,
    );

    final lastDay = days.last;
    final sundayOffset = (7 - lastDay.weekday) % 7;
    final sunday = DateTime(
      lastDay.year,
      lastDay.month,
      lastDay.day + sundayOffset,
    );

    final weeks = <List<DateTime>>[];
    var cursor = monday;
    while (!cursor.isAfter(sunday)) {
      final week = <DateTime>[];
      for (var i = 0; i < 7; i++) {
        week.add(DateTime(cursor.year, cursor.month, cursor.day + i));
      }
      weeks.add(week);
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 7);
    }
    return weeks;
  }

  // Index mémoïsé O(1) : jour -> tâches
  Map<String, List<StudyTask>> get _tasksByDayMap {
    if (!identical(_tasksForCache, _tasks) || _tasksByDay == null) {
      _tasksForCache = _tasks;
      final m = <String, List<StudyTask>>{};
      for (final t in _tasks) {
        final key = _dateKey(t.scheduledAt);
        m.putIfAbsent(key, () => []).add(t);
      }
      for (final list in m.values) {
        list.sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
      }
      _tasksByDay = m;
    }
    return _tasksByDay!;
  }

  List<StudyTask> _tasksForDay(DateTime day) =>
      _tasksByDayMap[_dateKey(day)] ?? const [];

  /// Retourne uniquement les heures effectivement occupées de la semaine, triées.
  List<int> _activeHoursForWeek(List<DateTime> weekDays) {
    final hours = <int>{};
    for (final d in weekDays) {
      for (final t in _tasksForDay(d)) {
        hours.add(t.scheduledAt.toLocal().hour);
      }
    }
    final sorted = hours.toList()..sort();
    return sorted;
  }

  Future<void> _toggleTaskStatus(StudyTask task) async {
    if (task.status == TaskStatus.completed) {
      final updated = task.copyWith(status: TaskStatus.pending);
      await DatabaseHelper.instance.updateTask(updated);
      if (mounted) await context.read<ScheduleProvider>().load();
    } else {
      if (mounted) {
        await context.read<ScheduleProvider>().completeTask(task.id);
      }
    }
    await _load();
  }

  void _showTaskDetailDialog(StudyTask task) {
    final c = context.colors;
    final accent = activityColor(
      task.activityType,
      matiereId: task.matiereId,
      context: context,
    );
    final isDone = task.status == TaskStatus.completed;

    showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return AppBottomSheet(
          title: task.displayTitle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        activityIcon(task.activityType, task.matiereId),
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.displayTitle,
                            style: context.text.titleLarge?.copyWith(
                              decoration: isDone
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: isDone ? c.textDisabled : c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${activitySubtitle(task.activityType)} • ${task.durationMinutes} min',
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.subtleSurface,
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    children: [
                      _detailRow(
                        context,
                        icon: Icons.calendar_today_rounded,
                        label: ctx.t('schedule_detail.date'),
                        value: TaskFormat.longDate(task.scheduledAt),
                      ),
                      const Divider(height: 16),
                      _detailRow(
                        context,
                        icon: Icons.schedule_rounded,
                        label: ctx.t('schedule_detail.time_slot'),
                        value: TaskFormat.timeRange(
                          task.scheduledAt,
                          task.durationMinutes,
                        ),
                      ),
                      const Divider(height: 16),
                      _detailRow(
                        context,
                        icon: Icons.check_circle_outline_rounded,
                        label: ctx.t('schedule_detail.status'),
                        value: isDone
                            ? ctx.t('schedule_detail.done')
                            : ctx.t('schedule_detail.todo'),
                        valueColor: isDone ? c.success : c.warning,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: isDone
                            ? ctx.t('schedule_detail.reopen')
                            : ctx.t('schedule_detail.mark_done'),
                        icon: isDone
                            ? Icons.replay_rounded
                            : Icons.check_circle_rounded,
                        color: isDone ? c.warning : c.success,
                        fullWidth: true,
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await _toggleTaskStatus(task);
                        },
                      ),
                    ),
                    if (task.isStudyActivity &&
                        task.matiereId != StudyTask.lifeRhythmMatiereId) ...[
                      const SizedBox(width: 12),
                      AppButton(
                        label: ctx.t('schedule_detail.open_course'),
                        icon: Icons.school_rounded,
                        color: accent,
                        onPressed: () {
                          Navigator.pop(ctx);
                          context.push('/cours/${task.matiereId}');
                        },
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    final c = context.colors;
    return Row(
      children: [
        Icon(icon, size: 18, color: c.textSecondary),
        const SizedBox(width: 10),
        Text(label, style: context.text.bodySmall),
        const Spacer(),
        Text(
          value,
          style: context.text.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: valueColor ?? c.textPrimary,
          ),
        ),
      ],
    );
  }

  // ── Export PDF haute qualité (palette Ngenou + heures actives uniquement) ──
  String _cleanPdfText(String text) {
    return text
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('•', '-')
        .replaceAll('…', '...')
        .replaceAll('Â«', '"')
        .replaceAll('Â»', '"')
        .replaceAll(
          RegExp(
            r'[\u{1F600}-\u{1F64F}\u{1F300}-\u{1F5FF}\u{1F680}-\u{1F6FF}\u{1F700}-\u{1F77F}\u{1F780}-\u{1F7FF}\u{1F800}-\u{1F8FF}\u{1F900}-\u{1F9FF}\u{1FA00}-\u{1FA6F}\u{1FA70}-\u{1FAFF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]',
            unicode: true,
          ),
          '',
        )
        .trim();
  }

  PdfColor _pdfActivityColor(ScheduleActivityType type) {
    return switch (type) {
      ScheduleActivityType.study => PdfColor.fromHex('1A73E8'),
      ScheduleActivityType.sleep => PdfColor.fromHex('3B82F6'),
      ScheduleActivityType.breakTime => PdfColor.fromHex('059669'),
      ScheduleActivityType.distraction => PdfColor.fromHex('D97706'),
      ScheduleActivityType.meal => PdfColor.fromHex('DB2777'),
      ScheduleActivityType.occupied => PdfColor.fromHex('475569'),
      ScheduleActivityType.other => PdfColor.fromHex('64748B'),
    };
  }

  PdfColor _pdfActivityBgColor(ScheduleActivityType type) {
    return switch (type) {
      ScheduleActivityType.study => PdfColor.fromHex('EBF3FE'),
      ScheduleActivityType.sleep => PdfColor.fromHex('EFF6FF'),
      ScheduleActivityType.breakTime => PdfColor.fromHex('ECFDF5'),
      ScheduleActivityType.distraction => PdfColor.fromHex('FFFBEB'),
      ScheduleActivityType.meal => PdfColor.fromHex('FDF2F8'),
      ScheduleActivityType.occupied => PdfColor.fromHex('F1F5F9'),
      ScheduleActivityType.other => PdfColor.fromHex('F8FAFC'),
    };
  }

  String _pdfActivityLegendLabel(ScheduleActivityType type, String langCode) {
    return switch (type) {
      ScheduleActivityType.study => AppL10n.trForCode(
        'schedule_detail.pdf_leg_study',
        langCode,
      ),
      ScheduleActivityType.breakTime => AppL10n.trForCode(
        'schedule_detail.pdf_leg_break',
        langCode,
      ),
      ScheduleActivityType.meal => AppL10n.trForCode(
        'schedule_detail.pdf_leg_meal',
        langCode,
      ),
      ScheduleActivityType.distraction => AppL10n.trForCode(
        'schedule_detail.pdf_leg_relax',
        langCode,
      ),
      ScheduleActivityType.sleep => AppL10n.trForCode(
        'schedule_detail.pdf_leg_sleep',
        langCode,
      ),
      ScheduleActivityType.occupied => AppL10n.trForCode(
        'schedule_detail.pdf_hour',
        langCode,
      ),
      ScheduleActivityType.other => AppL10n.trForCode(
        'schedule_detail.pdf_hour',
        langCode,
      ),
    };
  }

  pw.Widget _pdfLegendItem(String label, PdfColor color) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(
          width: 7,
          height: 7,
          decoration: pw.BoxDecoration(color: color, shape: pw.BoxShape.circle),
        ),
        pw.SizedBox(width: 4),
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: 7.2,
            color: PdfColor.fromHex('334155'),
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }

  pw.Widget _pdfKpiPill(String text, PdfColor accentColor) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.all(color: PdfColor.fromHex('E2E8F0'), width: 0.7),
      ),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Container(
            width: 5,
            height: 5,
            decoration: pw.BoxDecoration(
              color: accentColor,
              shape: pw.BoxShape.circle,
            ),
          ),
          pw.SizedBox(width: 5),
          pw.Text(
            text,
            style: pw.TextStyle(
              color: PdfColor.fromHex('0F172A'),
              fontSize: 7.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Future<String?> _resolvePdfLanguage(String appLang) async {
    final detected = detectScheduleContentLanguage(
      _schedule.titre,
      _tasks.map((t) => t.displayTitle),
    );
    if (detected == null || detected == appLang) {
      return appLang;
    }

    String langDisplayName(String code) => code == 'en' ? 'English' : 'Français';

    return showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        final c = dialogCtx.colors;
        return Dialog(
          backgroundColor: c.elevatedSurface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sheet),
            side: BorderSide(color: c.border),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: c.primaryContainer,
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                        ),
                        child: Icon(
                          Icons.translate_rounded,
                          color: c.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          dialogCtx.tRead('schedule_detail.pdf_lang_title'),
                          style: dialogCtx.text.titleMedium?.copyWith(
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    dialogCtx.tRead('schedule_detail.pdf_lang_subtitle'),
                    style: dialogCtx.text.bodyMedium?.copyWith(
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AppButton(
                    label:
                        '${langDisplayName(detected)} · ${dialogCtx.tRead('schedule_detail.pdf_lang_recommended')}',
                    icon: Icons.auto_awesome_rounded,
                    fullWidth: true,
                    onPressed: () => Navigator.of(dialogCtx).pop(detected),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  AppButton(
                    label:
                        '${langDisplayName(appLang)} · ${dialogCtx.tRead('schedule_detail.pdf_lang_app')}',
                    icon: Icons.language_rounded,
                    variant: AppButtonVariant.tonal,
                    fullWidth: true,
                    onPressed: () => Navigator.of(dialogCtx).pop(appLang),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  AppButton(
                    label: dialogCtx.tRead('common.cancel'),
                    variant: AppButtonVariant.text,
                    fullWidth: true,
                    onPressed: () => Navigator.of(dialogCtx).pop(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _exportPdf() async {
    if (_exportingPdf) return;
    final appLang = context.read<LocaleProvider>().languageCode;
    final langCode = await _resolvePdfLanguage(appLang);
    if (langCode == null || !mounted) return;

    setState(() => _exportingPdf = true);

    try {
      String trPdf(String key, [Map<String, String>? params]) =>
          _cleanPdfText(AppL10n.trForCode(key, langCode, params));

      final primaryColor = context.colors.primary;
      final primaryAccent = PdfColor.fromInt(primaryColor.toARGB32());
      final primarySoft = PdfColor.fromInt(
        Color.lerp(Colors.white, primaryColor, 0.10)!.toARGB32(),
      );
      final primaryBorder = PdfColor.fromInt(
        Color.lerp(Colors.white, primaryColor, 0.28)!.toARGB32(),
      );

      pw.MemoryImage? logoImage;
      try {
        final logoBytes = await rootBundle.load('assets/images/logo.png');
        logoImage = pw.MemoryImage(logoBytes.buffer.asUint8List());
      } catch (_) {}

      final monthsShort = AppL10n.trForCode(
        'schedule.months_short',
        langCode,
      ).split(',');
      final daysShort = AppL10n.trForCode(
        'schedule.days_short',
        langCode,
      ).split(',');
      String pdfShortDate(DateTime d) =>
          _cleanPdfText('${d.day} ${monthsShort[(d.month - 1).clamp(0, monthsShort.length - 1)]}');
      String pdfWeekday(DateTime d) => _cleanPdfText(
        daysShort[(d.weekday - 1).clamp(0, daysShort.length - 1)].toUpperCase(),
      );

      final weeks = _weeksInPeriod;
      final pdf = pw.Document();
      final borderHex = PdfColor.fromHex('DCE4EE');
      final generatedDate = pdfShortDate(DateTime.now());

      final nonEmptyWeeks = <({int index, List<DateTime> days})>[];
      for (var i = 0; i < weeks.length; i++) {
        if (_activeHoursForWeek(weeks[i]).isNotEmpty) {
          nonEmptyWeeks.add((index: i, days: weeks[i]));
        }
      }

    if (nonEmptyWeeks.isEmpty) {
      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(28),
          build: (_) => pw.Center(
            child: pw.Text(
              trPdf('schedule_detail.no_slots_week'),
              style: const pw.TextStyle(fontSize: 14, color: PdfColors.blueGrey700),
            ),
          ),
        ),
      );
    }

    for (var pIdx = 0; pIdx < nonEmptyWeeks.length; pIdx++) {
      final entry = nonEmptyWeeks[pIdx];
      final wIdx = entry.index;
      final weekDays = entry.days;
      final startStr = pdfShortDate(weekDays.first);
      final endStr = pdfShortDate(weekDays.last);
      final activeHours = _activeHoursForWeek(weekDays);
      final allWeekTasks = weekDays.expand((d) => _tasksForDay(d)).toList();
      final totalMinutes = allWeekTasks.fold<int>(
        0,
        (sum, t) => sum + t.durationMinutes,
      );
      final totalHoursStr = (totalMinutes / 60).toStringAsFixed(
        totalMinutes % 60 == 0 ? 0 : 1,
      );
      final presentTypes = allWeekTasks.map((t) => t.activityType).toSet();

      // Hauteur de ligne adaptative : uniquement les heures actives → lisibilité maximale
      final rowCellHeight = (400.0 / activeHours.length).clamp(26.0, 52.0);
      final compactCards = activeHours.length > 10;

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.symmetric(horizontal: 22, vertical: 18),
          build: (pw.Context ctx) {
            return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                // ─── En-tête éditorial clair aligné au thème Ngenou ─────────
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('F8FAFC'),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(8),
                    ),
                    border: pw.Border.all(
                      color: PdfColor.fromHex('E2E8F0'),
                      width: 0.7,
                    ),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Expanded(
                        child: pw.Row(
                          crossAxisAlignment: pw.CrossAxisAlignment.center,
                          children: [
                            pw.Container(
                              width: 4,
                              height: 38,
                              decoration: pw.BoxDecoration(
                                color: primaryAccent,
                                borderRadius: const pw.BorderRadius.all(
                                  pw.Radius.circular(2),
                                ),
                              ),
                            ),
                            pw.SizedBox(width: 10),
                            if (logoImage != null) ...[
                              pw.Container(
                                width: 32,
                                height: 32,
                                child: pw.Image(logoImage),
                              ),
                              pw.SizedBox(width: 10),
                            ],
                            pw.Expanded(
                              child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Row(
                                    children: [
                                      pw.Flexible(
                                        child: pw.Text(
                                          _cleanPdfText(_schedule.titre),
                                          style: pw.TextStyle(
                                            color: PdfColor.fromHex('0F172A'),
                                            fontWeight: pw.FontWeight.bold,
                                            fontSize: 14,
                                          ),
                                          maxLines: 1,
                                        ),
                                      ),
                                      pw.SizedBox(width: 8),
                                      pw.Container(
                                        padding: const pw.EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2.5,
                                        ),
                                        decoration: pw.BoxDecoration(
                                          color: primarySoft,
                                          borderRadius:
                                              const pw.BorderRadius.all(
                                                pw.Radius.circular(4),
                                              ),
                                          border: pw.Border.all(
                                            color: primaryBorder,
                                            width: 0.6,
                                          ),
                                        ),
                                        child: pw.Text(
                                          trPdf('schedule_detail.pdf_week', {
                                            'num': '${wIdx + 1}',
                                          }),
                                          style: pw.TextStyle(
                                            color: primaryAccent,
                                            fontWeight: pw.FontWeight.bold,
                                            fontSize: 7.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  pw.SizedBox(height: 3),
                                  pw.Text(
                                    trPdf('schedule_detail.pdf_range', {
                                      'start': startStr,
                                      'end': endStr,
                                    }),
                                    style: pw.TextStyle(
                                      color: PdfColor.fromHex('475569'),
                                      fontSize: 8.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.end,
                        children: [
                          pw.Row(
                            children: [
                              pw.Text(
                                'NGENOU',
                                style: pw.TextStyle(
                                  color: PdfColor.fromHex('0F172A'),
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 9.5,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              pw.SizedBox(width: 5),
                              pw.Text(
                                trPdf('schedule_detail.pdf_subtitle'),
                                style: pw.TextStyle(
                                  color: PdfColor.fromHex('64748B'),
                                  fontSize: 8,
                                ),
                              ),
                            ],
                          ),
                          pw.SizedBox(height: 5),
                          pw.Row(
                            children: [
                              _pdfKpiPill(
                                trPdf('schedule_detail.slots_planned', {
                                  'count': '${allWeekTasks.length}',
                                }),
                                primaryAccent,
                              ),
                              pw.SizedBox(width: 6),
                              _pdfKpiPill(
                                trPdf('schedule_detail.pdf_total_hours', {
                                  'hours': totalHoursStr,
                                }),
                                primaryAccent,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 12),

                // ─── Grille épurée (heures actives uniquement) ───────────────
                pw.Expanded(
                  child: pw.Align(
                    alignment: pw.Alignment.topCenter,
                    child: pw.Table(
                      border: pw.TableBorder.all(color: borderHex, width: 0.6),
                      columnWidths: const {
                        0: pw.FixedColumnWidth(50),
                        1: pw.FlexColumnWidth(1),
                        2: pw.FlexColumnWidth(1),
                        3: pw.FlexColumnWidth(1),
                        4: pw.FlexColumnWidth(1),
                        5: pw.FlexColumnWidth(1),
                        6: pw.FlexColumnWidth(1),
                        7: pw.FlexColumnWidth(1),
                      },
                      children: [
                        // En-tête des jours (clair et lisible, accent sur aujourd'hui)
                        pw.TableRow(
                          decoration: pw.BoxDecoration(
                            color: PdfColor.fromHex('F1F5F9'),
                          ),
                          children: [
                            pw.Container(
                              height: 30,
                              alignment: pw.Alignment.center,
                              color: PdfColor.fromHex('E8EEF5'),
                              child: pw.Text(
                                trPdf('schedule_detail.pdf_hour'),
                                style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                  fontSize: 7.5,
                                  color: PdfColor.fromHex('334155'),
                                ),
                              ),
                            ),
                            ...weekDays.map((d) {
                              final isToday = TaskFormat.isSameDay(
                                d,
                                DateTime.now(),
                              );
                              return pw.Container(
                                height: 30,
                                alignment: pw.Alignment.center,
                                color: isToday ? primarySoft : null,
                                child: pw.Column(
                                  mainAxisAlignment:
                                      pw.MainAxisAlignment.center,
                                  children: [
                                    pw.Text(
                                      pdfWeekday(d),
                                      style: pw.TextStyle(
                                        fontWeight: pw.FontWeight.bold,
                                        fontSize: 8,
                                        color: isToday
                                            ? primaryAccent
                                            : PdfColor.fromHex('0F172A'),
                                      ),
                                    ),
                                    pw.SizedBox(height: 1),
                                    pw.Text(
                                      pdfShortDate(d),
                                      style: pw.TextStyle(
                                        fontSize: 7,
                                        color: isToday
                                            ? primaryAccent
                                            : PdfColor.fromHex('475569'),
                                        fontWeight: pw.FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),

                        // Lignes des heures actives uniquement
                        ...List.generate(activeHours.length, (hIdx) {
                          final hour = activeHours[hIdx];
                          final isEvenRow = hIdx.isEven;
                          final rowBaseColor = isEvenRow
                              ? PdfColors.white
                              : PdfColor.fromHex('F8FAFC');

                          return pw.TableRow(
                            children: [
                              pw.Container(
                                constraints: pw.BoxConstraints(
                                  minHeight: rowCellHeight,
                                ),
                                alignment: pw.Alignment.center,
                                color: isEvenRow
                                    ? PdfColor.fromHex('F1F5F9')
                                    : PdfColor.fromHex('E8EEF5'),
                                child: pw.Text(
                                  '${hour.toString().padLeft(2, '0')}:00',
                                  style: pw.TextStyle(
                                    fontSize: 8,
                                    fontWeight: pw.FontWeight.bold,
                                    color: PdfColor.fromHex('1E293B'),
                                  ),
                                ),
                              ),
                              ...weekDays.map((d) {
                                final hourTasks = _tasksForDay(d)
                                    .where(
                                      (t) => t.scheduledAt.toLocal().hour == hour,
                                    )
                                    .toList();

                                if (hourTasks.isEmpty) {
                                  return pw.Container(
                                    constraints: pw.BoxConstraints(
                                      minHeight: rowCellHeight,
                                    ),
                                    color: rowBaseColor,
                                  );
                                }

                                final isMulti =
                                    hourTasks.length >= 2 || compactCards;

                                return pw.Container(
                                  constraints: pw.BoxConstraints(
                                    minHeight: rowCellHeight,
                                  ),
                                  color: rowBaseColor,
                                  padding: const pw.EdgeInsets.all(3),
                                  child: pw.Column(
                                    crossAxisAlignment:
                                        pw.CrossAxisAlignment.stretch,
                                    mainAxisAlignment:
                                        pw.MainAxisAlignment.center,
                                    children: hourTasks.map((t) {
                                      final accent = _pdfActivityColor(
                                        t.activityType,
                                      );
                                      final bg = _pdfActivityBgColor(
                                        t.activityType,
                                      );
                                      final isDone =
                                          t.status == TaskStatus.completed;
                                      final range = _cleanPdfText(
                                        TaskFormat.timeRange(
                                          t.scheduledAt,
                                          t.durationMinutes,
                                        ),
                                      );

                                      return pw.Container(
                                        margin: pw.EdgeInsets.only(
                                          bottom: isMulti ? 2 : 0,
                                        ),
                                        padding: pw.EdgeInsets.symmetric(
                                          horizontal: 5,
                                          vertical: isMulti ? 2.5 : 4,
                                        ),
                                        decoration: pw.BoxDecoration(
                                          color: bg,
                                          borderRadius:
                                              const pw.BorderRadius.all(
                                                pw.Radius.circular(3.5),
                                              ),
                                          border: pw.Border.all(
                                            color: accent,
                                            width: 0.45,
                                          ),
                                        ),
                                        child: pw.Row(
                                          crossAxisAlignment:
                                              pw.CrossAxisAlignment.center,
                                          children: [
                                            pw.Container(
                                              width: isMulti ? 2.2 : 2.8,
                                              height: isMulti ? 15 : 22,
                                              decoration: pw.BoxDecoration(
                                                color: accent,
                                                borderRadius:
                                                    const pw.BorderRadius.all(
                                                      pw.Radius.circular(2),
                                                    ),
                                              ),
                                            ),
                                            pw.SizedBox(width: 4),
                                            pw.Expanded(
                                              child: pw.Column(
                                                crossAxisAlignment:
                                                    pw.CrossAxisAlignment.start,
                                                children: [
                                                  pw.Row(
                                                    children: [
                                                      pw.Expanded(
                                                        child: pw.Text(
                                                          _cleanPdfText(
                                                            t.displayTitle,
                                                          ),
                                                          style: pw.TextStyle(
                                                            fontSize: isMulti
                                                                ? 6.8
                                                                : 8.2,
                                                            fontWeight:
                                                                pw
                                                                    .FontWeight
                                                                    .bold,
                                                            color:
                                                                PdfColor.fromHex(
                                                                  '0F172A',
                                                                ),
                                                            decoration: isDone
                                                                ? pw
                                                                      .TextDecoration
                                                                      .lineThrough
                                                                : null,
                                                          ),
                                                          maxLines: isMulti
                                                              ? 1
                                                              : 2,
                                                        ),
                                                      ),
                                                      if (isDone)
                                                        pw.Container(
                                                          width: 5,
                                                          height: 5,
                                                          margin:
                                                              const pw.EdgeInsets.only(
                                                                left: 3,
                                                              ),
                                                          decoration: pw.BoxDecoration(
                                                            color:
                                                                PdfColor.fromHex(
                                                                  '059669',
                                                                ),
                                                            shape: pw
                                                                .BoxShape
                                                                .circle,
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                  pw.SizedBox(height: 1.5),
                                                  pw.Text(
                                                    '$range - ${t.durationMinutes} min',
                                                    style: pw.TextStyle(
                                                      fontSize: isMulti
                                                          ? 5.6
                                                          : 6.6,
                                                      color: PdfColor.fromHex(
                                                        '475569',
                                                      ),
                                                      fontWeight:
                                                          pw.FontWeight.bold,
                                                    ),
                                                    maxLines: 1,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                );
                              }),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(height: 10),

                // ─── Pied de page : légende contextuelle + méta ─────────────
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: pw.BoxDecoration(
                    color: PdfColor.fromHex('F8FAFC'),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(6),
                    ),
                    border: pw.Border.all(color: borderHex, width: 0.6),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Expanded(
                        child: pw.Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: presentTypes
                              .where(
                                (t) =>
                                    t != ScheduleActivityType.other &&
                                    t != ScheduleActivityType.occupied,
                              )
                              .map(
                                (t) => _pdfLegendItem(
                                  _cleanPdfText(
                                    _pdfActivityLegendLabel(t, langCode),
                                  ),
                                  _pdfActivityColor(t),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      pw.SizedBox(width: 10),
                      pw.Row(
                        children: [
                          pw.Text(
                            trPdf('schedule_detail.pdf_generated_on', {
                              'date': generatedDate,
                            }),
                            style: pw.TextStyle(
                              fontSize: 7.2,
                              color: PdfColor.fromHex('64748B'),
                            ),
                          ),
                          pw.SizedBox(width: 10),
                          pw.Text(
                            trPdf('schedule_detail.pdf_footer', {
                              'num': '${pIdx + 1}',
                              'total': '${nonEmptyWeeks.length}',
                            }),
                            style: pw.TextStyle(
                              fontSize: 7.5,
                              color: PdfColor.fromHex('334155'),
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );
    }

      final bytes = await pdf.save();
      final safeTitle = _schedule.titre
          .replaceAll(RegExp(r'[^\w\-]+'), '_')
          .replaceAll(RegExp(r'_+'), '_')
          .trim();
      final filePrefix = langCode == 'en'
          ? 'study_schedule_'
          : 'emploi_du_temps_';
      final fileName =
          '$filePrefix${safeTitle.isEmpty ? 'ngenou' : safeTitle}.pdf';

      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        String? savedPath;
        try {
          savedPath = await FilePicker.saveFile(
            dialogTitle: AppL10n.trForCode(
              'schedule_detail.pdf_save_dialog_title',
              langCode,
            ),
            fileName: fileName,
            type: FileType.custom,
            allowedExtensions: const ['pdf'],
          );
          if (savedPath == null) return; // Annulé par l'utilisateur
        } catch (e) {
          debugPrint('FilePicker.saveFile fallback: $e');
          final downloadDir = await getDownloadsDirectory();
          if (downloadDir != null) {
            savedPath = '${downloadDir.path}${Platform.pathSeparator}$fileName';
          }
        }
        if (savedPath == null) {
          await Printing.layoutPdf(
            onLayout: (PdfPageFormat format) async => bytes,
            name: fileName,
          );
          return;
        }
        final finalPath = savedPath.toLowerCase().endsWith('.pdf')
            ? savedPath
            : '$savedPath.pdf';
        await File(finalPath).writeAsBytes(bytes);
        if (mounted) {
          final savedName = finalPath.split(RegExp(r'[\\/]')).last;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.tRead('lesson_ui.downloaded_file', {'name': savedName}),
              ),
              action: SnackBarAction(
                label: context.tRead('schedule_detail.pdf_print_action'),
                onPressed: () {
                  Printing.layoutPdf(
                    onLayout: (PdfPageFormat format) async => bytes,
                    name: fileName,
                  );
                },
              ),
            ),
          );
        }
        return;
      }

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => bytes,
        name: fileName,
      );
    } catch (e, st) {
      debugPrint('Erreur export PDF emploi du temps: $e\n$st');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(formatUserError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final weeks = _weeksInPeriod;
    final isDesktop = context.isDesktop;

    if (_selectedWeekIndex >= weeks.length && weeks.isNotEmpty) {
      _selectedWeekIndex = 0;
    }

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: c.textPrimary),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: c.divider),
        ),
        title: Text(
          _schedule.titre,
          style: context.text.titleLarge,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: _exportingPdf
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.primary,
                    ),
                  )
                : Icon(Icons.picture_as_pdf_rounded, color: c.primary),
            tooltip: context.t('schedule_detail.pdf_tooltip'),
            onPressed: (_loading || _exportingPdf) ? null : _exportPdf,
          ),
          IconButton(
            icon: Icon(Icons.edit_rounded, color: c.textPrimary),
            tooltip: context.t('common.edit'),
            onPressed: _openEdit,
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: c.textPrimary),
            onPressed: _load,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : weeks.isEmpty
          ? Center(
              child: Text(
                context.t('schedule_detail.no_period'),
                style: context.text.bodyMedium?.copyWith(
                  color: c.textSecondary,
                ),
              ),
            )
          : isDesktop
          ? _buildDesktopBody(context, weeks)
          : _buildMobileBody(context, weeks),
    );
  }

  Widget _buildDesktopBody(BuildContext context, List<List<DateTime>> weeks) {
    final activeWeekDays = weeks[_selectedWeekIndex];
    final activeHours = _activeHoursForWeek(activeWeekDays);

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1380),
        child: SingleChildScrollView(
          controller: _listScrollController,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (weeks.length > 1) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < weeks.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        AppChip(
                          label:
                              '${context.t('schedule_detail.week_label', {'num': '${i + 1}'})}  •  ${TaskFormat.shortDate(weeks[i].first)} - ${TaskFormat.shortDate(weeks[i].last)}',
                          selected: i == _selectedWeekIndex,
                          showCheck: false,
                          onTap: () => setState(() => _selectedWeekIndex = i),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              _DesktopWeekScheduleCard(
                key: ValueKey('desk_week_$_selectedWeekIndex'),
                weekIndex: _selectedWeekIndex,
                weekDays: activeWeekDays,
                activeHours: activeHours,
                schedule: _schedule,
                tasksForDay: _tasksForDay,
                onTaskTap: _showTaskDetailDialog,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileBody(BuildContext context, List<List<DateTime>> weeks) {
    final c = context.colors;
    return Column(
      children: [
        // Sélecteur segmenté Mobile : Vue Jour (défaut) vs Vue Grille
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildModeTab(
                    context: context,
                    icon: Icons.view_agenda_rounded,
                    label: context.t('schedule_detail.view_day'),
                    selected: !_mobileGridMode,
                    onTap: () => setState(() => _mobileGridMode = false),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildModeTab(
                    context: context,
                    icon: Icons.grid_view_rounded,
                    label: context.t('schedule_detail.view_grid'),
                    selected: _mobileGridMode,
                    onTap: () => setState(() => _mobileGridMode = true),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _listScrollController,
            physics: _tableGestureLocked
                ? const NeverScrollableScrollPhysics()
                : const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 64),
            itemCount: weeks.length,
            itemBuilder: (context, weekIdx) {
              final weekDays = weeks[weekIdx];
              final activeHours = _activeHoursForWeek(weekDays);
              return Padding(
                padding: const EdgeInsets.only(bottom: 24),
                child: _mobileGridMode
                    ? _MobileWeekGridCard(
                        weekIndex: weekIdx,
                        weekDays: weekDays,
                        activeHours: activeHours,
                        schedule: _schedule,
                        tasksForDay: _tasksForDay,
                        onTaskTap: _showTaskDetailDialog,
                        onScrollLockChange: (locked) {
                          if (_tableGestureLocked != locked) {
                            setState(() => _tableGestureLocked = locked);
                          }
                        },
                      )
                    : _MobileWeekDayListCard(
                        weekIndex: weekIdx,
                        weekDays: weekDays,
                        tasksForDay: _tasksForDay,
                        onTaskTap: _showTaskDetailDialog,
                      ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildModeTab({
    required BuildContext context,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return Material(
      color: selected ? c.cardSurface : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      elevation: selected ? 1 : 0,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? c.primary : c.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelLarge?.copyWith(
                  fontSize: 13,
                  color: selected ? c.primary : c.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Composants partagés pour les cellules de tâche ────────────────────────────

Widget _scheduleTaskPill({
  required BuildContext context,
  required StudyTask task,
  required bool compact,
  required VoidCallback onTap,
}) {
  final c = context.colors;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final isDone = task.status == TaskStatus.completed;
  final accent = activityColor(
    task.activityType,
    matiereId: task.matiereId,
    context: context,
  );

  return Material(
    color: Colors.transparent,
    child: InkWell(
      mouseCursor: SystemMouseCursors.click,
      hoverColor: accent.withValues(alpha: isDark ? 0.14 : 0.08),
      onTap: onTap,
      borderRadius: BorderRadius.circular(compact ? 6 : 8),
      child: Container(
        width: double.infinity,
        margin: EdgeInsets.only(bottom: compact ? 3 : 4),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 4 : 6,
        ),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
          borderRadius: BorderRadius.circular(compact ? 6 : 8),
          border: Border.all(
            color: accent.withValues(alpha: isDark ? 0.45 : 0.25),
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 3,
              height: compact ? 24 : 30,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            SizedBox(width: compact ? 5 : 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    task.displayTitle,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: compact ? 10.5 : 11.8,
                      fontWeight: FontWeight.w700,
                      height: 1.15,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                      color: isDone ? c.textDisabled : c.textPrimary,
                    ),
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${TaskFormat.time(task.scheduledAt.toLocal())} • ${task.durationMinutes} min',
                    style: context.text.labelSmall?.copyWith(
                      fontSize: compact ? 9 : 10,
                      color: c.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (isDone)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  Icons.check_circle_rounded,
                  size: compact ? 12 : 14,
                  color: c.success,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

// ── Vue Desktop : Grille hebdomadaire avec Ctrl+Molette & heures actives ─────

class _DesktopWeekScheduleCard extends StatefulWidget {
  final int weekIndex;
  final List<DateTime> weekDays;
  final List<int> activeHours;
  final StudySchedule schedule;
  final List<StudyTask> Function(DateTime day) tasksForDay;
  final void Function(StudyTask task) onTaskTap;

  const _DesktopWeekScheduleCard({
    super.key,
    required this.weekIndex,
    required this.weekDays,
    required this.activeHours,
    required this.schedule,
    required this.tasksForDay,
    required this.onTaskTap,
  });

  @override
  State<_DesktopWeekScheduleCard> createState() =>
      _DesktopWeekScheduleCardState();
}

class _DesktopWeekScheduleCardState extends State<_DesktopWeekScheduleCard> {
  double _scale = 1.0;
  final ScrollController _hScrollCtrl = ScrollController();

  @override
  void dispose() {
    _hScrollCtrl.dispose();
    super.dispose();
  }

  void _zoom(double factor) {
    setState(() {
      _scale = (_scale * factor).clamp(0.7, 1.85);
    });
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final ctrlHeld =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (ctrlHeld) {
      GestureBinding.instance.pointerSignalResolver.register(event, (e) {
        if (e is PointerScrollEvent && mounted) {
          _zoom(e.scrollDelta.dy < 0 ? 1.1 : 0.91);
        }
      });
      return;
    }

    // Quand la grille est zoomée (ou avec Shift / molette horizontale),
    // la molette permet de parcourir la grille horizontalement.
    if (!_hScrollCtrl.hasClients) return;
    final maxExtent = _hScrollCtrl.position.maxScrollExtent;
    if (maxExtent <= 1) return;

    final shiftHeld = HardwareKeyboard.instance.isShiftPressed;
    final hasDx = event.scrollDelta.dx.abs() > 0;
    if (_scale > 1.01 || shiftHeld || hasDx) {
      final delta = hasDx ? event.scrollDelta.dx : event.scrollDelta.dy;
      final pixels = _hScrollCtrl.position.pixels;
      final canMove =
          (delta > 0 && pixels < maxExtent - 0.5) ||
          (delta < 0 && pixels > 0.5);
      if (canMove) {
        GestureBinding.instance.pointerSignalResolver.register(event, (e) {
          if (e is PointerScrollEvent && _hScrollCtrl.hasClients) {
            final d = e.scrollDelta.dx.abs() > 0
                ? e.scrollDelta.dx
                : e.scrollDelta.dy;
            _hScrollCtrl.jumpTo(
              (_hScrollCtrl.position.pixels + d).clamp(0.0, maxExtent),
            );
          }
        });
      }
    }
  }

  void _openFullscreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullscreenSchedulePage(
          weekIndex: widget.weekIndex,
          weekDays: widget.weekDays,
          activeHours: widget.activeHours,
          schedule: widget.schedule,
          tasksForDay: widget.tasksForDay,
          onTaskTap: widget.onTaskTap,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final startDay = widget.weekDays.first;
    final endDay = widget.weekDays.last;
    final allWeekTasks = widget.weekDays
        .expand((d) => widget.tasksForDay(d))
        .toList();

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // En-tête de semaine + barre de zoom
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 12,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        context.t('schedule_detail.week_label', {
                          'num': '${widget.weekIndex + 1}',
                        }),
                        style: context.text.labelSmall?.copyWith(
                          color: c.onPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.t('schedule_detail.week_range', {
                            'start': TaskFormat.shortDate(startDay),
                            'end': TaskFormat.shortDate(endDay),
                          }),
                          style: context.text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 8,
                          children: [
                            Text(
                              context.t('schedule_detail.slots_planned', {
                                'count': '${allWeekTasks.length}',
                              }),
                              style: context.text.bodySmall,
                            ),
                            Text(
                              '•',
                              style: context.text.bodySmall?.copyWith(
                                color: c.textDisabled,
                              ),
                            ),
                            Text(
                              context.t('schedule_detail.active_hours_only', {
                                'count': '${widget.activeHours.length}',
                              }),
                              style: context.text.bodySmall?.copyWith(
                                color: c.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                // Contrôles de zoom propres
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: c.subtleSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.remove_rounded,
                          size: 18,
                          color: c.textPrimary,
                        ),
                        tooltip: context.t('schedule_detail.zoom_out'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _zoom(0.88),
                      ),
                      Container(
                        constraints: const BoxConstraints(minWidth: 46),
                        alignment: Alignment.center,
                        child: Text(
                          '${(_scale * 100).round()}%',
                          style: context.text.labelSmall?.copyWith(
                            color: c.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.add_rounded,
                          size: 18,
                          color: c.textPrimary,
                        ),
                        tooltip: context.t('schedule_detail.zoom_in'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _zoom(1.14),
                      ),
                      Container(
                        width: 1,
                        height: 18,
                        color: c.border,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.restart_alt_rounded,
                          size: 18,
                          color: c.textSecondary,
                        ),
                        tooltip: context.t('schedule_detail.reset_zoom'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _scale = 1.0),
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.open_in_full_rounded,
                          size: 17,
                          color: c.primary,
                        ),
                        tooltip: context.t('schedule_detail.fullscreen'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _openFullscreen(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Bandeau discret astuce Ctrl + Molette
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
            decoration: BoxDecoration(
              color: c.subtleSurface.withValues(alpha: 0.7),
              border: Border.symmetric(
                horizontal: BorderSide(color: c.divider),
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.mouse_rounded, size: 14, color: c.textSecondary),
                const SizedBox(width: 7),
                Text(
                  context.t('schedule_detail.pc_zoom_hint'),
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),

          // Contenu : uniquement les heures actives
          if (widget.activeHours.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.event_available_rounded,
                      size: 40,
                      color: c.textDisabled,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      context.t('schedule_detail.no_slots_week'),
                      style: context.text.bodyMedium?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final hourColW = 72.0 * _scale.clamp(0.85, 1.3);
                final naturalDayW = ((constraints.maxWidth - hourColW) / 7)
                    .clamp(124.0, 220.0);
                final dayColW = naturalDayW * _scale;

                return Listener(
                  onPointerSignal: _handlePointerSignal,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: const {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: Scrollbar(
                      controller: _hScrollCtrl,
                      thumbVisibility: _scale > 1.01,
                      child: SingleChildScrollView(
                        controller: _hScrollCtrl,
                        scrollDirection: Axis.horizontal,
                        physics: const ClampingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // En-tête des 7 jours
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: hourColW,
                                  height: 52,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: c.subtleSurface,
                                    border: Border(
                                      right: BorderSide(color: c.divider),
                                      bottom: BorderSide(color: c.divider),
                                    ),
                                  ),
                                  child: Text(
                                    context.t('schedule_detail.hour_col'),
                                    style: context.text.labelSmall?.copyWith(
                                      color: c.textSecondary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                for (final d in widget.weekDays)
                                  _buildDayHeader(
                                    context,
                                    day: d,
                                    width: dayColW,
                                    height: 52,
                                  ),
                              ],
                            ),
                            // Lignes horaires actives uniquement
                            for (var i = 0; i < widget.activeHours.length; i++)
                              _buildActiveHourRow(
                                context,
                                hour: widget.activeHours[i],
                                hourColW: hourColW,
                                dayColW: dayColW,
                                isLast: i == widget.activeHours.length - 1,
                                isAlt: i.isOdd,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildDayHeader(
    BuildContext context, {
    required DateTime day,
    required double width,
    required double height,
  }) {
    final c = context.colors;
    final isToday = TaskFormat.isSameDay(day, DateTime.now());
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isToday ? c.primaryContainer : c.subtleSurface,
        border: Border(
          right: BorderSide(color: c.divider),
          bottom: BorderSide(
            color: isToday ? c.primary : c.divider,
            width: isToday ? 2 : 1,
          ),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            TaskFormat.weekdayShort(day).split(' ').first,
            style: context.text.labelMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: isToday ? c.primary : c.textPrimary,
            ),
          ),
          Text(
            '${day.day} ${TaskFormat.shortDate(day).split(' ').last}',
            style: context.text.labelSmall?.copyWith(
              color: isToday ? c.primary : c.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveHourRow(
    BuildContext context, {
    required int hour,
    required double hourColW,
    required double dayColW,
    required bool isLast,
    required bool isAlt,
  }) {
    final c = context.colors;
    final minH = 74.0 * _scale.clamp(0.8, 1.4);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: hourColW,
            constraints: BoxConstraints(minHeight: minH),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.subtleSurface.withValues(alpha: isAlt ? 0.9 : 0.55),
              border: Border(
                right: BorderSide(color: c.divider),
                bottom: isLast
                    ? BorderSide.none
                    : BorderSide(color: c.divider),
              ),
            ),
            child: Text(
              '${hour.toString().padLeft(2, '0')}:00',
              style: context.text.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: c.textSecondary,
              ),
            ),
          ),
          for (final d in widget.weekDays)
            Container(
              width: dayColW,
              constraints: BoxConstraints(minHeight: minH),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isAlt
                    ? c.subtleSurface.withValues(alpha: 0.25)
                    : Colors.transparent,
                border: Border(
                  right: BorderSide(color: c.divider),
                  bottom: isLast
                      ? BorderSide.none
                      : BorderSide(color: c.divider),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: widget
                    .tasksForDay(d)
                    .where((t) => t.scheduledAt.toLocal().hour == hour)
                    .map(
                      (task) => _scheduleTaskPill(
                        context: context,
                        task: task,
                        compact: false,
                        onTap: () => widget.onTaskTap(task),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Vue Mobile par défaut : Bande de jours + Timeline propre ─────────────────

class _MobileWeekDayListCard extends StatefulWidget {
  final int weekIndex;
  final List<DateTime> weekDays;
  final List<StudyTask> Function(DateTime day) tasksForDay;
  final void Function(StudyTask task) onTaskTap;

  const _MobileWeekDayListCard({
    required this.weekIndex,
    required this.weekDays,
    required this.tasksForDay,
    required this.onTaskTap,
  });

  @override
  State<_MobileWeekDayListCard> createState() => _MobileWeekDayListCardState();
}

class _MobileWeekDayListCardState extends State<_MobileWeekDayListCard> {
  late int _selectedDayIdx;

  @override
  void initState() {
    super.initState();
    final todayIdx = widget.weekDays.indexWhere(
      (d) => TaskFormat.isSameDay(d, DateTime.now()),
    );
    if (todayIdx != -1) {
      _selectedDayIdx = todayIdx;
    } else {
      final firstWithTasks = widget.weekDays.indexWhere(
        (d) => widget.tasksForDay(d).isNotEmpty,
      );
      _selectedDayIdx = firstWithTasks != -1 ? firstWithTasks : 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final selectedDay = widget.weekDays[_selectedDayIdx];
    final dayTasks = widget.tasksForDay(selectedDay);
    final totalWeekTasks = widget.weekDays
        .expand((d) => widget.tasksForDay(d))
        .length;

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    context.t('schedule_detail.week_label', {
                      'num': '${widget.weekIndex + 1}',
                    }),
                    style: context.text.labelSmall?.copyWith(
                      color: c.onPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.t('schedule_detail.week_range', {
                      'start': TaskFormat.shortDate(widget.weekDays.first),
                      'end': TaskFormat.shortDate(widget.weekDays.last),
                    }),
                    style: context.text.titleSmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  context.t('schedule_detail.slots_planned', {
                    'count': '$totalWeekTasks',
                  }),
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          // Sélecteur des 7 jours
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              children: List.generate(widget.weekDays.length, (i) {
                final d = widget.weekDays[i];
                final selected = i == _selectedDayIdx;
                final hasTasks = widget.tasksForDay(d).isNotEmpty;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _selectedDayIdx = i),
                    child: AnimatedContainer(
                      duration: AppDurations.fast,
                      width: 50,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: selected ? c.primary : c.subtleSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected ? c.primary : c.border,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            () {
                              final w = TaskFormat.weekdayShort(d)
                                  .split(' ')
                                  .first;
                              return w.length > 3 ? w.substring(0, 3) : w;
                            }(),
                            style: context.text.labelSmall?.copyWith(
                              fontSize: 10,
                              color: selected ? c.onPrimary : c.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${d.day}',
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: selected ? c.onPrimary : c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: hasTasks
                                  ? (selected ? c.onPrimary : c.primary)
                                  : Colors.transparent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          Divider(height: 1, color: c.divider),
          // Timeline des tâches occupées du jour sélectionné
          if (dayTasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              child: Center(
                child: Text(
                  context.t('schedule_detail.no_slots_day'),
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: dayTasks.map((task) {
                  final isDone = task.status == TaskStatus.completed;
                  final accent = activityColor(
                    task.activityType,
                    matiereId: task.matiereId,
                    context: context,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => widget.onTaskTap(task),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.subtleSurface.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: c.border),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 56,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    TaskFormat.time(task.scheduledAt.toLocal()),
                                    style: context.text.titleSmall?.copyWith(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${task.durationMinutes} min',
                                    style: context.text.labelSmall?.copyWith(
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 4,
                              height: 38,
                              margin: const EdgeInsets.only(right: 12),
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    task.displayTitle,
                                    style: context.text.titleSmall?.copyWith(
                                      decoration: isDone
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: isDone
                                          ? c.textDisabled
                                          : c.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    activitySubtitle(task.activityType),
                                    style: context.text.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (isDone)
                              Icon(
                                Icons.check_circle_rounded,
                                size: 20,
                                color: c.success,
                              )
                            else
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: c.textSecondary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Vue Grille Mobile (pinch-to-zoom, heures actives uniquement) ─────────────

class _MobileWeekGridCard extends StatefulWidget {
  final int weekIndex;
  final List<DateTime> weekDays;
  final List<int> activeHours;
  final StudySchedule schedule;
  final List<StudyTask> Function(DateTime day) tasksForDay;
  final void Function(StudyTask task) onTaskTap;
  final void Function(bool locked) onScrollLockChange;

  const _MobileWeekGridCard({
    required this.weekIndex,
    required this.weekDays,
    required this.activeHours,
    required this.schedule,
    required this.tasksForDay,
    required this.onTaskTap,
    required this.onScrollLockChange,
  });

  @override
  State<_MobileWeekGridCard> createState() => _MobileWeekGridCardState();
}

class _MobileWeekGridCardState extends State<_MobileWeekGridCard> {
  late final TransformationController _transController;
  double _currentScale = 1.0;
  bool _initializedFit = false;

  static const double _hourColWidth = 58.0;
  static const double _dayColWidth = 128.0;
  static const double _hourRowHeight = 70.0;

  @override
  void initState() {
    super.initState();
    _transController = TransformationController()
      ..addListener(() {
        final s = _transController.value.getMaxScaleOnAxis();
        if ((s - _currentScale).abs() > 0.02 && mounted) {
          setState(() => _currentScale = s);
        }
      });
  }

  @override
  void dispose() {
    _transController.dispose();
    super.dispose();
  }

  void _fitToWidth(double availableWidth, double tableWidth) {
    final targetScale = (availableWidth / tableWidth).clamp(0.28, 1.0);
    setState(() {
      _transController.value = Matrix4.diagonal3Values(
        targetScale,
        targetScale,
        1.0,
      );
      _currentScale = targetScale;
    });
  }

  void _openFullscreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullscreenSchedulePage(
          weekIndex: widget.weekIndex,
          weekDays: widget.weekDays,
          activeHours: widget.activeHours,
          schedule: widget.schedule,
          tasksForDay: widget.tasksForDay,
          onTaskTap: widget.onTaskTap,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tableWidth = _hourColWidth + (widget.weekDays.length * _dayColWidth);

    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_initializedFit && constraints.maxWidth > 0) {
          _initializedFit = true;
          final initScale = (constraints.maxWidth / tableWidth).clamp(
            0.3,
            0.95,
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _transController.value = Matrix4.diagonal3Values(
                  initScale,
                  initScale,
                  1.0,
                );
                _currentScale = initScale;
              });
            }
          });
        }

        final height = (widget.activeHours.length * _hourRowHeight + 60).clamp(
          180.0,
          440.0,
        );

        return AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        context.t('schedule_detail.week_label', {
                          'num': '${widget.weekIndex + 1}',
                        }),
                        style: context.text.labelSmall?.copyWith(
                          color: c.onPrimary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${TaskFormat.shortDate(widget.weekDays.first)} - ${TaskFormat.shortDate(widget.weekDays.last)}',
                        style: context.text.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.fit_screen_rounded,
                        size: 19,
                        color: c.primary,
                      ),
                      tooltip: context.t('schedule_detail.fit_screen'),
                      onPressed: () =>
                          _fitToWidth(constraints.maxWidth, tableWidth),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.open_in_full_rounded,
                        size: 18,
                        color: c.primary,
                      ),
                      tooltip: context.t('schedule_detail.fullscreen'),
                      onPressed: () => _openFullscreen(context),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: c.divider),
              if (widget.activeHours.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text(
                      context.t('schedule_detail.no_slots_week'),
                      style: context.text.bodySmall,
                    ),
                  ),
                )
              else
                Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (_) => widget.onScrollLockChange(true),
                  onPointerUp: (_) => widget.onScrollLockChange(false),
                  onPointerCancel: (_) => widget.onScrollLockChange(false),
                  child: SizedBox(
                    height: height,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(AppRadius.card),
                      ),
                      child: InteractiveViewer(
                        transformationController: _transController,
                        constrained: false,
                        boundaryMargin: const EdgeInsets.all(double.infinity),
                        minScale: 0.25,
                        maxScale: 2.5,
                        child: SizedBox(
                          width: tableWidth,
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: _hourColWidth,
                                    height: 44,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: c.subtleSurface,
                                      border: Border.all(
                                        color: c.divider,
                                        width: 0.7,
                                      ),
                                    ),
                                    child: Text(
                                      context.t('schedule_detail.hour_col'),
                                      style: context.text.labelSmall?.copyWith(
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ),
                                  for (final d in widget.weekDays)
                                    Container(
                                      width: _dayColWidth,
                                      height: 44,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color:
                                            TaskFormat.isSameDay(
                                              d,
                                              DateTime.now(),
                                            )
                                            ? c.primaryContainer
                                            : c.subtleSurface,
                                        border: Border.all(
                                          color: c.divider,
                                          width: 0.7,
                                        ),
                                      ),
                                      child: Text(
                                        '${TaskFormat.weekdayShort(d).split(' ').first} ${d.day}',
                                        style: context.text.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  TaskFormat.isSameDay(
                                                    d,
                                                    DateTime.now(),
                                                  )
                                                  ? c.primary
                                                  : c.textPrimary,
                                            ),
                                      ),
                                    ),
                                ],
                              ),
                              for (final hour in widget.activeHours)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: _hourColWidth,
                                      height: _hourRowHeight,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: c.subtleSurface,
                                        border: Border.all(
                                          color: c.divider,
                                          width: 0.7,
                                        ),
                                      ),
                                      child: Text(
                                        '${hour.toString().padLeft(2, '0')}:00',
                                        style: context.text.labelSmall
                                            ?.copyWith(
                                              color: c.textSecondary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    for (final d in widget.weekDays)
                                      Container(
                                        width: _dayColWidth,
                                        height: _hourRowHeight,
                                        padding: const EdgeInsets.all(3),
                                        decoration: BoxDecoration(
                                          border: Border.all(
                                            color: c.divider,
                                            width: 0.7,
                                          ),
                                        ),
                                        child: SingleChildScrollView(
                                          physics:
                                              const NeverScrollableScrollPhysics(),
                                          child: Column(
                                            children: widget
                                                .tasksForDay(d)
                                                .where(
                                                  (t) =>
                                                      t.scheduledAt
                                                          .toLocal()
                                                          .hour ==
                                                      hour,
                                                )
                                                .map(
                                                  (task) => _scheduleTaskPill(
                                                    context: context,
                                                    task: task,
                                                    compact: true,
                                                    onTap: () =>
                                                        widget.onTaskTap(task),
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

// ── Plein écran (Ctrl+Molette sur PC, pinch sur mobile, heures actives) ──────

class _FullscreenSchedulePage extends StatefulWidget {
  final int weekIndex;
  final List<DateTime> weekDays;
  final List<int> activeHours;
  final StudySchedule schedule;
  final List<StudyTask> Function(DateTime day) tasksForDay;
  final void Function(StudyTask task) onTaskTap;

  const _FullscreenSchedulePage({
    required this.weekIndex,
    required this.weekDays,
    required this.activeHours,
    required this.schedule,
    required this.tasksForDay,
    required this.onTaskTap,
  });

  @override
  State<_FullscreenSchedulePage> createState() =>
      _FullscreenSchedulePageState();
}

class _FullscreenSchedulePageState extends State<_FullscreenSchedulePage> {
  double _scale = 1.0;
  final ScrollController _hScrollCtrl = ScrollController();

  @override
  void dispose() {
    _hScrollCtrl.dispose();
    super.dispose();
  }

  void _zoom(double factor) {
    setState(() {
      _scale = (_scale * factor).clamp(0.5, 2.2);
    });
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final ctrlHeld =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (ctrlHeld) {
      GestureBinding.instance.pointerSignalResolver.register(event, (e) {
        if (e is PointerScrollEvent && mounted) {
          _zoom(e.scrollDelta.dy < 0 ? 1.12 : 0.89);
        }
      });
      return;
    }

    if (!_hScrollCtrl.hasClients) return;
    final maxExtent = _hScrollCtrl.position.maxScrollExtent;
    if (maxExtent <= 1) return;

    final shiftHeld = HardwareKeyboard.instance.isShiftPressed;
    final hasDx = event.scrollDelta.dx.abs() > 0;
    if (_scale > 1.01 || shiftHeld || hasDx) {
      final delta = hasDx ? event.scrollDelta.dx : event.scrollDelta.dy;
      final pixels = _hScrollCtrl.position.pixels;
      final canMove =
          (delta > 0 && pixels < maxExtent - 0.5) ||
          (delta < 0 && pixels > 0.5);
      if (canMove) {
        GestureBinding.instance.pointerSignalResolver.register(event, (e) {
          if (e is PointerScrollEvent && _hScrollCtrl.hasClients) {
            final d = e.scrollDelta.dx.abs() > 0
                ? e.scrollDelta.dx
                : e.scrollDelta.dy;
            _hScrollCtrl.jumpTo(
              (_hScrollCtrl.position.pixels + d).clamp(0.0, maxExtent),
            );
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final startDay = widget.weekDays.first;
    final endDay = widget.weekDays.last;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        iconTheme: IconThemeData(color: c.textPrimary),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: c.divider),
        ),
        title: Text(
          '${context.t('schedule_detail.week_label', {'num': '${widget.weekIndex + 1}'})} • ${TaskFormat.shortDate(startDay)} - ${TaskFormat.shortDate(endDay)}',
          style: context.text.titleMedium,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.zoom_out_rounded, color: c.textPrimary),
            tooltip: context.t('schedule_detail.zoom_out'),
            onPressed: () => _zoom(0.85),
          ),
          Center(
            child: Text(
              '${(_scale * 100).round()}%',
              style: context.text.labelSmall?.copyWith(
                color: c.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.zoom_in_rounded, color: c.textPrimary),
            tooltip: context.t('schedule_detail.zoom_in'),
            onPressed: () => _zoom(1.18),
          ),
          IconButton(
            icon: Icon(Icons.restart_alt_rounded, color: c.textSecondary),
            tooltip: context.t('schedule_detail.reset_zoom'),
            onPressed: () => setState(() => _scale = 1.0),
          ),
        ],
      ),
      body: widget.activeHours.isEmpty
          ? Center(
              child: Text(
                context.t('schedule_detail.no_slots_week'),
                style: context.text.bodyMedium?.copyWith(
                  color: c.textSecondary,
                ),
              ),
            )
          : Listener(
              onPointerSignal: _handlePointerSignal,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final hourColW = 74.0 * _scale.clamp(0.85, 1.3);
                  final baseDayW = ((constraints.maxWidth - 32 - hourColW) / 7)
                      .clamp(120.0, 260.0);
                  final dayColW = baseDayW * _scale;

                  return ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: const {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                      },
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Scrollbar(
                        controller: _hScrollCtrl,
                        thumbVisibility: _scale > 1.01,
                        child: SingleChildScrollView(
                          controller: _hScrollCtrl,
                          scrollDirection: Axis.horizontal,
                          child: Container(
                            decoration: BoxDecoration(
                              color: c.cardSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadius.card,
                              ),
                              border: Border.all(color: c.divider),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: hourColW,
                                      height: 52,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: c.subtleSurface,
                                        border: Border(
                                          right: BorderSide(color: c.divider),
                                          bottom: BorderSide(color: c.divider),
                                        ),
                                    ),
                                    child: Text(
                                      context.t('schedule_detail.hour_col'),
                                      style: context.text.labelSmall?.copyWith(
                                        color: c.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  for (final d in widget.weekDays)
                                    Container(
                                      width: dayColW,
                                      height: 52,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color:
                                            TaskFormat.isSameDay(
                                              d,
                                              DateTime.now(),
                                            )
                                            ? c.primaryContainer
                                            : c.subtleSurface,
                                        border: Border(
                                          right: BorderSide(color: c.divider),
                                          bottom: BorderSide(color: c.divider),
                                        ),
                                      ),
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            TaskFormat.weekdayShort(
                                              d,
                                            ).split(' ').first,
                                            style: context.text.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  color:
                                                      TaskFormat.isSameDay(
                                                        d,
                                                        DateTime.now(),
                                                      )
                                                      ? c.primary
                                                      : c.textPrimary,
                                                ),
                                          ),
                                          Text(
                                            '${d.day} ${TaskFormat.shortDate(d).split(' ').last}',
                                            style: context.text.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      TaskFormat.isSameDay(
                                                        d,
                                                        DateTime.now(),
                                                      )
                                                      ? c.primary
                                                      : c.textSecondary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              for (
                                var i = 0;
                                i < widget.activeHours.length;
                                i++
                              )
                                IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Container(
                                        width: hourColW,
                                        constraints: BoxConstraints(
                                          minHeight:
                                              76.0 * _scale.clamp(0.8, 1.4),
                                        ),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: c.subtleSurface,
                                          border: Border(
                                            right: BorderSide(color: c.divider),
                                            bottom:
                                                i ==
                                                    widget.activeHours.length -
                                                        1
                                                ? BorderSide.none
                                                : BorderSide(color: c.divider),
                                          ),
                                        ),
                                        child: Text(
                                          '${widget.activeHours[i].toString().padLeft(2, '0')}:00',
                                          style: context.text.labelMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: c.textSecondary,
                                              ),
                                        ),
                                      ),
                                      for (final d in widget.weekDays)
                                        Container(
                                          width: dayColW,
                                          constraints: BoxConstraints(
                                            minHeight:
                                                76.0 * _scale.clamp(0.8, 1.4),
                                          ),
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            border: Border(
                                              right: BorderSide(
                                                color: c.divider,
                                              ),
                                              bottom:
                                                  i ==
                                                      widget
                                                              .activeHours
                                                              .length -
                                                          1
                                                  ? BorderSide.none
                                                  : BorderSide(
                                                      color: c.divider,
                                                    ),
                                            ),
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: widget
                                                .tasksForDay(d)
                                                .where(
                                                  (t) =>
                                                      t.scheduledAt
                                                          .toLocal()
                                                          .hour ==
                                                      widget.activeHours[i],
                                                )
                                                .map(
                                                  (task) => _scheduleTaskPill(
                                                    context: context,
                                                    task: task,
                                                    compact: false,
                                                    onTap: () =>
                                                        widget.onTaskTap(task),
                                                  ),
                                                )
                                                .toList(),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
              ),
            ),
    );
  }
}
