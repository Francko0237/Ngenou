import 'dart:convert';

import '../../modules/modules_registry.dart';
import '../database/database_helper.dart';
import '../models/study_task.dart';
import '../models/task_priority.dart';
import '../providers/custom_courses_provider.dart';
import '../providers/defis_provider.dart';
import '../providers/locale_provider.dart';
import '../providers/progression_provider.dart';
import '../providers/projets_provider.dart';
import '../providers/schedule_provider.dart';
import 'auth_service.dart';

/// Tâche proposée par Ngenou IA pour ajout au planning après validation utilisateur.
class AiProposedTask {
  final String title;
  final DateTime scheduledAt;
  final int durationMinutes;
  final TaskPriority priority;
  final String? matiereId;
  final String? matiereNom;
  final bool hasOverlapWarning;

  const AiProposedTask({
    required this.title,
    required this.scheduledAt,
    required this.durationMinutes,
    this.priority = TaskPriority.normal,
    this.matiereId,
    this.matiereNom,
    this.hasOverlapWarning = false,
  });
}

/// Proposition groupée (1 à 5 sessions) affichée en carte interactive dans le chat.
class AiScheduleProposal {
  final String id;
  final String planTitle;
  final List<AiProposedTask> tasks;

  const AiScheduleProposal({
    required this.id,
    required this.planTitle,
    required this.tasks,
  });
}

/// Résultat retourné par un exécuteur d'outil local.
class AiToolExecutionResult {
  final String toolOutputJson;
  final AiScheduleProposal? proposal;

  const AiToolExecutionResult({
    required this.toolOutputJson,
    this.proposal,
  });
}

/// Contexte optionnel regroupant les Providers de l'écran appelant.
/// Si un provider est absent, l'outil se replie sur SQLite / [ModulesRegistry].
class AiToolContext {
  final CustomCoursesProvider? customCourses;
  final ProgressionProvider? progression;
  final ProjetsProvider? projets;
  final ScheduleProvider? schedule;
  final DefisProvider? defis;

  const AiToolContext({
    this.customCourses,
    this.progression,
    this.projets,
    this.schedule,
    this.defis,
  });
}

/// Registre des outils locaux (Function Calling) exposés à Ngenou IA.
///
/// Permet à l'assistant d'effectuer des vérifications précises sur les données
/// locales (planning, créneaux libres, progression, plan de cours, contenu d'une
/// leçon, projets, défis) sans jamais envoyer toute la base en une seule fois,
/// et de proposer des ajouts au planning via des cartes interactives.
class AiAppToolsRegistry {
  static const int _maxToolOutputChars = 1800;

  /// Déclarations OpenAI / DeepSeek des 8 outils disponibles.
  static const List<Map<String, dynamic>> toolDeclarations = [
    {
      'type': 'function',
      'function': {
        'name': 'get_schedule',
        'description':
            'Read the learner timetable/tasks from the app for a specific range or date.',
        'parameters': {
          'type': 'object',
          'properties': {
            'range': {
              'type': 'string',
              'enum': ['today', 'tomorrow', 'week', 'late', 'date'],
              'description': 'Target window.',
            },
            'date': {
              'type': 'string',
              'description': 'Required if range="date". Format YYYY-MM-DD.',
            },
          },
          'required': ['range'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'get_free_slots',
        'description':
            'Find available free time slots (07:00-22:00) on a given date.',
        'parameters': {
          'type': 'object',
          'properties': {
            'date': {
              'type': 'string',
              'description': '"today", "tomorrow", or YYYY-MM-DD.',
            },
            'min_duration_min': {
              'type': 'integer',
              'description': 'Minimum free slot length in minutes (default 30).',
            },
          },
          'required': ['date'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'get_progression',
        'description':
            'Read detailed learner progress (% and mastered/weak notions).',
        'parameters': {
          'type': 'object',
          'properties': {
            'subject_query': {
              'type': 'string',
              'description': 'Optional subject name filter.',
            },
          },
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'get_course_outline',
        'description':
            'Get the list of notions and lesson titles for one specific course.',
        'parameters': {
          'type': 'object',
          'properties': {
            'subject_query': {
              'type': 'string',
              'description': 'Course or subject name.',
            },
          },
          'required': ['subject_query'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'get_lesson_content',
        'description':
            'Read the excerpt of one specific lesson inside a course.',
        'parameters': {
          'type': 'object',
          'properties': {
            'subject_query': {
              'type': 'string',
              'description': 'Course or subject name.',
            },
            'topic_query': {
              'type': 'string',
              'description': 'Notion or lesson title keyword.',
            },
          },
          'required': ['subject_query', 'topic_query'],
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'get_projects',
        'description': 'List active learning projects and linked courses.',
        'parameters': {
          'type': 'object',
          'properties': {},
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'get_daily_challenges',
        'description': 'Read daily challenges status, streak, and recent stats.',
        'parameters': {
          'type': 'object',
          'properties': {},
        },
      },
    },
    {
      'type': 'function',
      'function': {
        'name': 'propose_schedule_tasks',
        'description':
            'Propose 1 to 5 study sessions as an interactive card so the learner can add them to their timetable in one tap. Write plan_title and every task title strictly in the learner reply language (never default to English). Never claim they are already added.',
        'parameters': {
          'type': 'object',
          'properties': {
            'plan_title': {
              'type': 'string',
              'description': 'Short title for the study plan card.',
            },
            'tasks': {
              'type': 'array',
              'minItems': 1,
              'maxItems': 5,
              'items': {
                'type': 'object',
                'properties': {
                  'title': {'type': 'string'},
                  'date': {
                    'type': 'string',
                    'description': 'YYYY-MM-DD',
                  },
                  'start_time': {
                    'type': 'string',
                    'description': 'HH:mm (24h)',
                  },
                  'duration_minutes': {
                    'type': 'integer',
                    'description': '15 to 180 minutes.',
                  },
                  'priority': {
                    'type': 'string',
                    'enum': ['normal', 'urgent'],
                  },
                  'subject_name': {'type': 'string'},
                },
                'required': ['title', 'date', 'start_time', 'duration_minutes'],
              },
            },
          },
          'required': ['plan_title', 'tasks'],
        },
      },
    },
  ];

  /// Retourne la clé i18n du statut discret affiché pendant l'exécution d'un outil.
  static String statusLocalizationKeyForTool(String toolName) {
    switch (toolName) {
      case 'get_schedule':
        return 'ai_chat.tool_checking_schedule';
      case 'get_free_slots':
        return 'ai_chat.tool_checking_free_slots';
      case 'get_progression':
        return 'ai_chat.tool_checking_progression';
      case 'get_course_outline':
      case 'get_lesson_content':
        return 'ai_chat.tool_checking_course';
      case 'get_projects':
        return 'ai_chat.tool_checking_projects';
      case 'get_daily_challenges':
        return 'ai_chat.tool_checking_challenges';
      case 'propose_schedule_tasks':
        return 'ai_chat.tool_preparing_plan';
      default:
        return 'ai_chat.typing';
    }
  }

  /// Calcule les créneaux libres entre [dayStartMin] et [dayEndMin] après fusion
  /// des intervalles occupés. Fonction pure testable sans SQLite.
  static List<({String start, String end, int minutes})> computeFreeSlots({
    required List<({int startMin, int endMin})> busyIntervals,
    int dayStartMin = 7 * 60,
    int dayEndMin = 22 * 60,
    int minDurationMin = 30,
  }) {
    final safeMinDur = minDurationMin.clamp(10, 240);
    final clipped = <({int startMin, int endMin})>[];
    for (final interval in busyIntervals) {
      final s = interval.startMin.clamp(dayStartMin, dayEndMin);
      final e = interval.endMin.clamp(dayStartMin, dayEndMin);
      if (e > s) {
        clipped.add((startMin: s, endMin: e));
      }
    }
    clipped.sort((a, b) => a.startMin.compareTo(b.startMin));

    // Fusion des intervalles qui se chevauchent ou se touchent
    final merged = <({int startMin, int endMin})>[];
    for (final item in clipped) {
      if (merged.isEmpty || item.startMin > merged.last.endMin) {
        merged.add(item);
      } else if (item.endMin > merged.last.endMin) {
        merged[merged.length - 1] = (
          startMin: merged.last.startMin,
          endMin: item.endMin,
        );
      }
    }

    final free = <({String start, String end, int minutes})>[];
    int cursor = dayStartMin;
    for (final busy in merged) {
      final gap = busy.startMin - cursor;
      if (gap >= safeMinDur) {
        free.add((
          start: _formatMinutes(cursor),
          end: _formatMinutes(busy.startMin),
          minutes: gap,
        ));
      }
      if (busy.endMin > cursor) {
        cursor = busy.endMin;
      }
    }
    final tail = dayEndMin - cursor;
    if (tail >= safeMinDur) {
      free.add((
        start: _formatMinutes(cursor),
        end: _formatMinutes(dayEndMin),
        minutes: tail,
      ));
    }
    return free;
  }

  /// Parse et valide les arguments de `propose_schedule_tasks`.
  /// Retourne `null` si aucune tâche valide n'est présente.
  static AiScheduleProposal? parseScheduleProposalArgs(
    Map<String, dynamic> args, {
    List<({String id, String name})> availableSubjects = const [],
    List<StudyTask> existingTasks = const [],
  }) {
    final rawTasks = args['tasks'];
    if (rawTasks is! List || rawTasks.isEmpty) return null;

    final planTitle = (args['plan_title']?.toString().trim().isNotEmpty ?? false)
        ? args['plan_title'].toString().trim()
        : 'Study Plan';

    final tasks = <AiProposedTask>[];
    for (final item in rawTasks.take(5)) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final title = map['title']?.toString().trim() ?? '';
      final dateStr = map['date']?.toString().trim() ?? '';
      final timeStr = map['start_time']?.toString().trim() ?? '';
      if (title.isEmpty || dateStr.isEmpty || timeStr.isEmpty) continue;

      final parsedDate = _parseIsoDate(dateStr);
      final parsedTime = _parseTimeHm(timeStr);
      if (parsedDate == null || parsedTime == null) continue;

      final scheduledAt = DateTime(
        parsedDate.year,
        parsedDate.month,
        parsedDate.day,
        parsedTime.hour,
        parsedTime.minute,
      );
      final rawDur = map['duration_minutes'];
      final durInt = rawDur is num
          ? rawDur.toInt()
          : (int.tryParse(rawDur?.toString() ?? '') ?? 45);
      final durationMinutes = durInt.clamp(15, 180);

      final priority = TaskPriority.fromString(
        map['priority']?.toString().toLowerCase(),
      );

      final rawSubj = map['subject_name']?.toString().trim();
      String? matiereId;
      String? matiereNom = (rawSubj != null && rawSubj.isNotEmpty) ? rawSubj : null;
      if (rawSubj != null && rawSubj.isNotEmpty && availableSubjects.isNotEmpty) {
        final q = rawSubj.toLowerCase();
        for (final s in availableSubjects) {
          final sn = s.name.toLowerCase();
          if (sn == q || sn.contains(q) || q.contains(sn)) {
            matiereId = s.id;
            matiereNom = s.name;
            break;
          }
        }
      }

      final endAt = scheduledAt.add(Duration(minutes: durationMinutes));
      bool hasOverlap = false;
      for (final existing in existingTasks) {
        if (!existing.isPending) continue;
        final exStart = existing.scheduledAt;
        final exEnd = exStart.add(Duration(minutes: existing.durationMinutes));
        if (scheduledAt.isBefore(exEnd) && endAt.isAfter(exStart)) {
          hasOverlap = true;
          break;
        }
      }

      tasks.add(
        AiProposedTask(
          title: title,
          scheduledAt: scheduledAt,
          durationMinutes: durationMinutes,
          priority: priority,
          matiereId: matiereId,
          matiereNom: matiereNom,
          hasOverlapWarning: hasOverlap,
        ),
      );
    }

    if (tasks.isEmpty) return null;
    final id = 'prop_${DateTime.now().microsecondsSinceEpoch}';
    return AiScheduleProposal(id: id, planTitle: planTitle, tasks: tasks);
  }

  /// Construit le snapshot dynamique ultra-compact (~60–90 tokens) pour le Bloc 3.
  static Future<String> buildCompactDynamicContext({
    required String username,
    required AppLanguageOption replyLanguage,
    AiToolContext? toolContext,
  }) async {
    final now = DateTime.now();
    final dateStr = _formatDate(now);
    final timeStr = _formatMinutes(now.hour * 60 + now.minute);

    final grade = AuthService.cachedSchoolGrade;
    final progProvider = toolContext?.progression;
    final scheduleProvider = toolContext?.schedule;

    // Liste compacte des cours (titre + % uniquement, aucun contenu de leçon)
    final matieres = ModulesRegistry.matieres;
    final courseParts = <String>[];
    for (final m in matieres.take(12)) {
      if (progProvider != null) {
        final pct = progProvider.getProgressionGlobale(m.id).round();
        courseParts.add('${m.nom} ($pct%)');
      } else {
        courseParts.add(m.nom);
      }
    }
    final coursesSummary =
        courseParts.isEmpty ? '—' : courseParts.join(', ');

    int pendingToday = 0;
    try {
      if (scheduleProvider != null) {
        pendingToday = scheduleProvider.countPendingForDate(now);
      } else {
        final todayTasks = await DatabaseHelper.instance.getTasksForDate(now);
        pendingToday = todayTasks.where((t) => t.isPending).length;
      }
    } catch (_) {}

    final gradePart =
        (grade != null && grade.isNotEmpty) ? ', level: $grade' : '';
    return 'REQUIRED REPLY LANGUAGE: ${replyLanguage.englishName} (${replyLanguage.nativeName}). '
        'Write 100% of your reply and any proposed schedule titles in ${replyLanguage.nativeName}. '
        'NEVER switch to English because of English tool names or JSON keys.\n'
        'LEARNER SNAPSHOT — "$username"$gradePart | '
        'Local time: $dateStr $timeStr | '
        'Pending tasks today: $pendingToday | '
        'Courses: $coursesSummary.\n'
        'TOOLS: Call local read tools only when the question needs personal app data. '
        'Call propose_schedule_tasks when proposing 1-5 study sessions (learner confirms via card).';
  }

  /// Injecte un rappel de langue directement dans le résultat JSON d'un outil
  /// pour empêcher le modèle de basculer vers l'anglais après un tool_call.
  static String attachReplyLanguage(
    String toolJson,
    AppLanguageOption replyLanguage,
  ) {
    final tag =
        '${replyLanguage.nativeName} (${replyLanguage.englishName}) — reply strictly in ${replyLanguage.nativeName}';
    try {
      final decoded = jsonDecode(toolJson);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        map['_reply_language'] = tag;
        return jsonEncode(map);
      }
    } catch (_) {}
    const maxBase = _maxToolOutputChars;
    final clipped =
        toolJson.length > maxBase ? '${toolJson.substring(0, maxBase)}...' : toolJson;
    return '$clipped\n[REQUIRED REPLY LANGUAGE: $tag]';
  }

  /// Exécute localement un outil demandé par DeepSeek et retourne un JSON compact.
  static Future<AiToolExecutionResult> executeTool(
    String name,
    Map<String, dynamic> args, {
    AiToolContext? toolContext,
  }) async {
    try {
      switch (name) {
        case 'get_schedule':
          return await _execGetSchedule(args, toolContext);
        case 'get_free_slots':
          return await _execGetFreeSlots(args, toolContext);
        case 'get_progression':
          return await _execGetProgression(args, toolContext);
        case 'get_course_outline':
          return await _execGetCourseOutline(args, toolContext);
        case 'get_lesson_content':
          return await _execGetLessonContent(args, toolContext);
        case 'get_projects':
          return await _execGetProjects(toolContext);
        case 'get_daily_challenges':
          return await _execGetDailyChallenges(toolContext);
        case 'propose_schedule_tasks':
          return await _execProposeScheduleTasks(args, toolContext);
        default:
          return AiToolExecutionResult(
            toolOutputJson: jsonEncode({'error': 'Unknown tool: $name'}),
          );
      }
    } catch (e) {
      return AiToolExecutionResult(
        toolOutputJson: jsonEncode({'error': 'Local tool failed: $e'}),
      );
    }
  }

  static Future<AiToolExecutionResult> _execGetSchedule(
    Map<String, dynamic> args,
    AiToolContext? ctx,
  ) async {
    final db = DatabaseHelper.instance;
    final range = (args['range']?.toString().toLowerCase() ?? 'today').trim();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    List<StudyTask> tasks = [];
    String label = range;

    if (range == 'today') {
      tasks = await _loadTasksForDate(today, ctx);
    } else if (range == 'tomorrow') {
      final d = today.add(const Duration(days: 1));
      tasks = await _loadTasksForDate(d, ctx);
      label = _formatDate(d);
    } else if (range == 'date') {
      final d = _parseIsoDate(args['date']?.toString().trim() ?? '') ?? today;
      tasks = await _loadTasksForDate(d, ctx);
      label = _formatDate(d);
    } else if (range == 'week') {
      final collected = <StudyTask>[];
      for (int i = 0; i < 7; i++) {
        final d = today.add(Duration(days: i));
        collected.addAll(await _loadTasksForDate(d, ctx));
      }
      tasks = collected;
    } else if (range == 'late') {
      final pending = await db.getAllPendingTasks();
      tasks = pending.where((t) => t.isLate).toList();
    } else {
      tasks = await _loadTasksForDate(today, ctx);
    }

    final items = tasks.take(20).map((t) {
      return {
        'title': t.displayTitle,
        'subject': t.matiereNom,
        'date': _formatDate(t.scheduledAt),
        'time': _formatMinutes(t.scheduledAt.hour * 60 + t.scheduledAt.minute),
        'duration_min': t.durationMinutes,
        'priority': t.priority.name,
        'status': t.isLate ? 'late' : t.status.name,
      };
    }).toList();

    return AiToolExecutionResult(
      toolOutputJson: _compactJson({
        'range': label,
        'count': tasks.length,
        'tasks': items,
      }),
    );
  }

  static Future<AiToolExecutionResult> _execGetFreeSlots(
    Map<String, dynamic> args,
    AiToolContext? ctx,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final rawDate = (args['date']?.toString().trim().toLowerCase() ?? 'today');
    final DateTime targetDate;
    if (rawDate == 'today') {
      targetDate = today;
    } else if (rawDate == 'tomorrow') {
      targetDate = today.add(const Duration(days: 1));
    } else {
      targetDate = _parseIsoDate(rawDate) ?? today;
    }

    final rawMinDur = args['min_duration_min'];
    final minDuration = rawMinDur is num
        ? rawMinDur.toInt()
        : (int.tryParse(rawMinDur?.toString() ?? '') ?? 30);

    final tasks = await _loadTasksForDate(targetDate, ctx);
    final busy = <({int startMin, int endMin})>[];
    for (final t in tasks) {
      if (!t.isPending) continue;
      final start = t.scheduledAt.hour * 60 + t.scheduledAt.minute;
      busy.add((startMin: start, endMin: start + t.durationMinutes));
    }

    // Si on demande aujourd'hui, ne pas proposer les créneaux déjà passés
    final isToday = targetDate.year == now.year &&
        targetDate.month == now.month &&
        targetDate.day == now.day;
    final dayStart = isToday ? ((now.hour * 60 + now.minute + 15).clamp(7 * 60, 22 * 60)) : 7 * 60;

    final freeSlots = computeFreeSlots(
      busyIntervals: busy,
      dayStartMin: dayStart,
      dayEndMin: 22 * 60,
      minDurationMin: minDuration,
    );

    return AiToolExecutionResult(
      toolOutputJson: _compactJson({
        'date': _formatDate(targetDate),
        'free_slots': freeSlots
            .map((s) => {'start': s.start, 'end': s.end, 'minutes': s.minutes})
            .toList(),
      }),
    );
  }

  static Future<AiToolExecutionResult> _execGetProgression(
    Map<String, dynamic> args,
    AiToolContext? ctx,
  ) async {
    final query = args['subject_query']?.toString().trim().toLowerCase() ?? '';
    final db = DatabaseHelper.instance;
    final progProvider = ctx?.progression;

    final matieres = ModulesRegistry.matieres.where((m) {
      if (query.isEmpty) return true;
      final n = m.nom.toLowerCase();
      return n.contains(query) || query.contains(n);
    }).toList();

    final summary = <Map<String, dynamic>>[];
    for (final m in matieres.take(10)) {
      final notions = ModulesRegistry.getNotions(m.id);
      final progs = progProvider != null
          ? progProvider.getProgressions(m.id)
          : await db.getProgressionsByMatiere(m.id);

      final mastered = <String>[];
      final weakOrOngoing = <String>[];
      double weight = 0.0;

      for (final n in notions) {
        final p = progs.where((e) => e.notionId == n.id).firstOrNull;
        if (p == null) continue;
        if (p.statut == 'termine') {
          mastered.add(n.titre);
          weight += 1.0;
        } else if (p.statut == 'en_cours') {
          final pct = ((p.progressionLecture > 0 ? p.progressionLecture : 0.25) * 100).round();
          weakOrOngoing.add('${n.titre} ($pct%)');
          weight += p.progressionLecture > 0 ? p.progressionLecture : 0.25;
        }
      }

      final globalPct = progProvider != null
          ? progProvider.getProgressionGlobale(m.id).round()
          : (notions.isEmpty ? 0 : ((weight / notions.length) * 100).round());

      summary.add({
        'subject': m.nom,
        'progress_pct': globalPct,
        'total_notions': notions.length,
        'mastered_count': mastered.length,
        if (query.isNotEmpty) 'mastered': mastered.take(8).toList(),
        if (weakOrOngoing.isNotEmpty) 'in_progress': weakOrOngoing.take(6).toList(),
      });
    }

    return AiToolExecutionResult(
      toolOutputJson: _compactJson({'subjects': summary}),
    );
  }

  static Future<AiToolExecutionResult> _execGetCourseOutline(
    Map<String, dynamic> args,
    AiToolContext? ctx,
  ) async {
    final query = args['subject_query']?.toString().trim().toLowerCase() ?? '';
    final customProvider = ctx?.customCourses;
    if (customProvider != null && !customProvider.isLoaded) {
      await customProvider.loadCustomCourses();
    }

    final matiere = _findMatiere(query);
    if (matiere == null) {
      return AiToolExecutionResult(
        toolOutputJson: jsonEncode({'error': 'Course not found', 'query': query}),
      );
    }

    final module = customProvider?.modules
        .where((mod) => mod.matiere.id == matiere.id)
        .firstOrNull;

    final notions = ModulesRegistry.getNotions(matiere.id).take(15).map((n) {
      final lessonTitles = module != null
          ? module.getLeconsByNotion(n.id).map((l) => l.titre).take(8).toList()
          : const <String>[];
      return {
        'notion': n.titre,
        if (lessonTitles.isNotEmpty) 'lessons': lessonTitles,
      };
    }).toList();

    return AiToolExecutionResult(
      toolOutputJson: _compactJson({
        'subject': matiere.nom,
        'notions': notions,
      }),
    );
  }

  static Future<AiToolExecutionResult> _execGetLessonContent(
    Map<String, dynamic> args,
    AiToolContext? ctx,
  ) async {
    final subjQuery = args['subject_query']?.toString().trim().toLowerCase() ?? '';
    final topicQuery = args['topic_query']?.toString().trim().toLowerCase() ?? '';

    final customProvider = ctx?.customCourses;
    if (customProvider != null && !customProvider.isLoaded) {
      await customProvider.loadCustomCourses();
    }

    final matiere = _findMatiere(subjQuery);
    if (matiere == null) {
      return AiToolExecutionResult(
        toolOutputJson: jsonEncode({'error': 'Course not found', 'subject': subjQuery}),
      );
    }

    final module = customProvider?.modules
        .where((mod) => mod.matiere.id == matiere.id)
        .firstOrNull;
    if (module == null) {
      final notions = ModulesRegistry.getNotions(matiere.id)
          .where((n) => n.titre.toLowerCase().contains(topicQuery))
          .map((n) => n.titre)
          .take(5)
          .toList();
      return AiToolExecutionResult(
        toolOutputJson: _compactJson({
          'subject': matiere.nom,
          'note': 'Built-in course outline only; ask the learner to open the lesson for full text.',
          'matching_notions': notions,
        }),
      );
    }

    for (final n in ModulesRegistry.getNotions(matiere.id)) {
      final notionMatch = n.titre.toLowerCase().contains(topicQuery);
      final lecons = module.getLeconsByNotion(n.id);
      for (final l in lecons) {
        if (notionMatch || l.titre.toLowerCase().contains(topicQuery)) {
          final body = l.contenu.length > 1400
              ? '${l.contenu.substring(0, 1400)}…'
              : l.contenu;
          return AiToolExecutionResult(
            toolOutputJson: _compactJson({
              'subject': matiere.nom,
              'notion': n.titre,
              'lesson': l.titre,
              'content': body,
            }),
          );
        }
      }
    }

    return AiToolExecutionResult(
      toolOutputJson: jsonEncode({
        'error': 'Lesson not found',
        'subject': matiere.nom,
        'topic': topicQuery,
      }),
    );
  }

  static Future<AiToolExecutionResult> _execGetProjects(AiToolContext? ctx) async {
    final projetsProvider = ctx?.projets;
    if (projetsProvider == null) {
      return AiToolExecutionResult(
        toolOutputJson: jsonEncode({'projects': []}),
      );
    }
    final active = projetsProvider.projets.where((p) => !p.isSystem).take(10).map((p) {
      final courseNames = p.matiereIds
          .map((id) => ModulesRegistry.matieres.where((m) => m.id == id).firstOrNull?.nom)
          .whereType<String>()
          .toList();
      return {
        'name': p.nom,
        if (p.objectif != null && p.objectif!.isNotEmpty) 'goal': p.objectif,
        'courses': courseNames,
      };
    }).toList();

    return AiToolExecutionResult(
      toolOutputJson: _compactJson({'projects': active}),
    );
  }

  static Future<AiToolExecutionResult> _execGetDailyChallenges(
    AiToolContext? ctx,
  ) async {
    final defis = ctx?.defis;
    final summary = defis != null
        ? defis.statsSummary
        : await DatabaseHelper.instance.getDailyChallengesStatsSummary();
    final todayDone = defis?.todaySession?.completed ?? false;
    return AiToolExecutionResult(
      toolOutputJson: _compactJson({
        'today_completed': todayDone,
        'summary': summary,
      }),
    );
  }

  static Future<AiToolExecutionResult> _execProposeScheduleTasks(
    Map<String, dynamic> args,
    AiToolContext? ctx,
  ) async {
    final subjects = ModulesRegistry.matieres
        .map((m) => (id: m.id, name: m.nom))
        .toList();

    // Charger les tâches des prochains jours pour détecter les éventuels chevauchements
    final existingTasks = <StudyTask>[];
    final rawTasks = args['tasks'];
    if (rawTasks is List) {
      final dates = <String>{};
      for (final item in rawTasks.take(5)) {
        if (item is Map && item['date'] != null) {
          dates.add(item['date'].toString().trim());
        }
      }
      for (final ds in dates) {
        final d = _parseIsoDate(ds);
        if (d != null) {
          existingTasks.addAll(await _loadTasksForDate(d, ctx));
        }
      }
    }

    final proposal = parseScheduleProposalArgs(
      args,
      availableSubjects: subjects,
      existingTasks: existingTasks,
    );

    if (proposal == null) {
      return AiToolExecutionResult(
        toolOutputJson: jsonEncode({
          'ok': false,
          'error': 'No valid tasks provided. Use YYYY-MM-DD and HH:mm.',
        }),
      );
    }

    return AiToolExecutionResult(
      proposal: proposal,
      toolOutputJson: _compactJson({
        'ok': true,
        'status': 'awaiting_user_confirmation',
        'plan_title': proposal.planTitle,
        'task_count': proposal.tasks.length,
        'overlaps': proposal.tasks.where((t) => t.hasOverlapWarning).length,
      }),
    );
  }

  static Future<List<StudyTask>> _loadTasksForDate(
    DateTime day,
    AiToolContext? ctx,
  ) async {
    if (ctx?.schedule != null) {
      return ctx!.schedule!.getTasksForDate(day);
    }
    return DatabaseHelper.instance.getTasksForDate(day);
  }

  static dynamic _findMatiere(String query) {
    if (query.isEmpty) return null;
    final all = ModulesRegistry.matieres;
    for (final m in all) {
      if (m.nom.toLowerCase() == query || m.id.toLowerCase() == query) {
        return m;
      }
    }
    for (final m in all) {
      final n = m.nom.toLowerCase();
      if (n.contains(query) || query.contains(n)) {
        return m;
      }
    }
    return null;
  }

  static String _compactJson(Map<String, dynamic> data) {
    final encoded = jsonEncode(data);
    if (encoded.length <= _maxToolOutputChars) return encoded;
    return '${encoded.substring(0, _maxToolOutputChars - 3)}...';
  }

  static DateTime? _parseIsoDate(String raw) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (m == null) return null;
    final y = int.tryParse(m.group(1)!);
    final mo = int.tryParse(m.group(2)!);
    final d = int.tryParse(m.group(3)!);
    if (y == null || mo == null || d == null) return null;
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return DateTime(y, mo, d);
  }

  static ({int hour, int minute})? _parseTimeHm(String raw) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(raw);
    if (m == null) return null;
    final h = int.tryParse(m.group(1)!);
    final min = int.tryParse(m.group(2)!);
    if (h == null || min == null) return null;
    if (h < 0 || h > 23 || min < 0 || min > 59) return null;
    return (hour: h, minute: min);
  }

  static String _formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _formatMinutes(int totalMinutes) {
    final h = (totalMinutes ~/ 60).clamp(0, 23);
    final m = (totalMinutes % 60).clamp(0, 59);
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
}
