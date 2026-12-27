import 'package:material_ui/material_ui.dart';
import '../database/database_helper.dart';
import '../localization/app_l10n.dart';
import '../models/badge.dart';
import '../widgets/badge_unlocked_dialog.dart';

class BadgeService {
  static final BadgeService instance = BadgeService._init();
  BadgeService._init();

  List<AppBadge> get defaultBadges => [
    AppBadge(
      id: 'first_defi',
      nom: AppL10n.tr('badges.first_defi_name'),
      description: AppL10n.tr('badges.first_defi_desc'),
      icone: '🎯',
      category: 'streak',
      conditionDesc: AppL10n.tr('badges.first_defi_cond'),
    ),
    AppBadge(
      id: 'defi_streak_3',
      nom: AppL10n.tr('badges.defi_streak_3_name'),
      description: AppL10n.tr('badges.defi_streak_3_desc'),
      icone: '🔥',
      category: 'streak',
      conditionDesc: AppL10n.tr('badges.defi_streak_3_cond'),
    ),
    AppBadge(
      id: 'defi_streak_7',
      nom: AppL10n.tr('badges.defi_streak_7_name'),
      description: AppL10n.tr('badges.defi_streak_7_desc'),
      icone: '⚡',
      category: 'streak',
      conditionDesc: AppL10n.tr('badges.defi_streak_7_cond'),
    ),
    AppBadge(
      id: 'defi_streak_30',
      nom: AppL10n.tr('badges.defi_streak_30_name'),
      description: AppL10n.tr('badges.defi_streak_30_desc'),
      icone: '👑',
      category: 'streak',
      conditionDesc: AppL10n.tr('badges.defi_streak_30_cond'),
    ),
    AppBadge(
      id: 'perfect_defi',
      nom: AppL10n.tr('badges.perfect_defi_name'),
      description: AppL10n.tr('badges.perfect_defi_desc'),
      icone: '⭐',
      category: 'excellence',
      conditionDesc: AppL10n.tr('badges.perfect_defi_cond'),
    ),
    AppBadge(
      id: 'first_notion',
      nom: AppL10n.tr('badges.first_notion_name'),
      description: AppL10n.tr('badges.first_notion_desc'),
      icone: '📖',
      category: 'learning',
      conditionDesc: AppL10n.tr('badges.first_notion_cond'),
    ),
    AppBadge(
      id: 'notions_5',
      nom: AppL10n.tr('badges.notions_5_name'),
      description: AppL10n.tr('badges.notions_5_desc'),
      icone: '🎓',
      category: 'learning',
      conditionDesc: AppL10n.tr('badges.notions_5_cond'),
    ),
    AppBadge(
      id: 'notions_20',
      nom: AppL10n.tr('badges.notions_20_name'),
      description: AppL10n.tr('badges.notions_20_desc'),
      icone: '🏆',
      category: 'learning',
      conditionDesc: AppL10n.tr('badges.notions_20_cond'),
    ),
    AppBadge(
      id: 'first_algo',
      nom: AppL10n.tr('badges.first_algo_name'),
      description: AppL10n.tr('badges.first_algo_desc'),
      icone: '💻',
      category: 'algo',
      conditionDesc: AppL10n.tr('badges.first_algo_cond'),
    ),
    AppBadge(
      id: 'algo_5',
      nom: AppL10n.tr('badges.algo_5_name'),
      description: AppL10n.tr('badges.algo_5_desc'),
      icone: '🚀',
      category: 'algo',
      conditionDesc: AppL10n.tr('badges.algo_5_cond'),
    ),
    AppBadge(
      id: 'perfect_score',
      nom: AppL10n.tr('badges.perfect_score_name'),
      description: AppL10n.tr('badges.perfect_score_desc'),
      icone: '💎',
      category: 'excellence',
      conditionDesc: AppL10n.tr('badges.perfect_score_cond'),
    ),
    AppBadge(
      id: 'first_course',
      nom: AppL10n.tr('badges.first_course_name'),
      description: AppL10n.tr('badges.first_course_desc'),
      icone: '✨',
      category: 'creative',
      conditionDesc: AppL10n.tr('badges.first_course_cond'),
    ),
    AppBadge(
      id: 'first_project',
      nom: AppL10n.tr('badges.first_project_name'),
      description: AppL10n.tr('badges.first_project_desc'),
      icone: '📋',
      category: 'creative',
      conditionDesc: AppL10n.tr('badges.first_project_cond'),
    ),
    AppBadge(
      id: 'early_bird',
      nom: AppL10n.tr('badges.early_bird_name'),
      description: AppL10n.tr('badges.early_bird_desc'),
      icone: '🌅',
      category: 'activity',
      conditionDesc: AppL10n.tr('badges.early_bird_cond'),
    ),
    AppBadge(
      id: 'night_owl',
      nom: AppL10n.tr('badges.night_owl_name'),
      description: AppL10n.tr('badges.night_owl_desc'),
      icone: '🦉',
      category: 'activity',
      conditionDesc: AppL10n.tr('badges.night_owl_cond'),
    ),
  ];

  /// Récupère la liste de tous les badges avec leur état de verrouillage
  Future<List<AppBadge>> getAllBadgesWithLockState() async {
    final db = DatabaseHelper.instance;
    final unlocked = await db.getUnlockedBadges();

    return defaultBadges.map((badge) {
      final found = unlocked.where((b) => b.id == badge.id).firstOrNull;
      if (found != null) {
        return badge.copyWith(unlockedAt: found.unlockedAt);
      }
      return badge;
    }).toList();
  }

  /// Vérifie si de nouveaux badges ont été débloqués et affiche les popups.
  /// La protection contre les doublons repose uniquement sur [isBadgeUnlocked]
  /// qui interroge la base SQLite : si un badge est déjà en base avec
  /// unlocked_at non null, on passe — aucun popup ne s'affiche.
  Future<List<AppBadge>> checkAndUnlock(BuildContext context, {Set<String>? categories}) async {
    final db = DatabaseHelper.instance;
    final List<AppBadge> newlyUnlocked = [];

    // Récupérer les stats globales
    final streak = await db.getDefiStreak();
    final completedNotions = await db.getCompletedNotionsCount();
    final customCourses = await db.getCustomCoursesCount();
    final projects = await db.getProjectsCount();
    final solvedAlgos = await db.countSolvedAlgos();
    final perfectDefi = await db.hasPerfectDefi();
    final perfectScore = await db.hasPerfectMatiereScore();

    final now = DateTime.now();
    final hour = now.hour;

    for (final baseBadge in defaultBadges) {
      // Filtrer par catégorie si demandé
      if (categories != null && !categories.contains(baseBadge.category)) {
        continue;
      }

      final isUnlocked = await db.isBadgeUnlocked(baseBadge.id);
      if (isUnlocked) continue;

      bool conditionMet = false;

      switch (baseBadge.id) {
        case 'first_defi':
          // Streak >= 1 ou au moins une session terminée
          conditionMet = streak >= 1;
          break;
        case 'defi_streak_3':
          conditionMet = streak >= 3;
          break;
        case 'defi_streak_7':
          conditionMet = streak >= 7;
          break;
        case 'defi_streak_30':
          conditionMet = streak >= 30;
          break;
        case 'perfect_defi':
          conditionMet = perfectDefi;
          break;
        case 'first_notion':
          conditionMet = completedNotions >= 1;
          break;
        case 'notions_5':
          conditionMet = completedNotions >= 5;
          break;
        case 'notions_20':
          conditionMet = completedNotions >= 20;
          break;
        case 'first_algo':
          conditionMet = solvedAlgos >= 1;
          break;
        case 'algo_5':
          conditionMet = solvedAlgos >= 5;
          break;
        case 'perfect_score':
          conditionMet = perfectScore;
          break;
        case 'first_course':
          conditionMet = customCourses >= 1;
          break;
        case 'first_project':
          conditionMet = projects >= 1;
          break;
        case 'early_bird':
          // Débloquable si le défi actuel est fait avant 8h
          // Mais on doit s'assurer qu'au moins 1 défi a été fait
          conditionMet = streak >= 1 && hour < 8;
          break;
        case 'night_owl':
          // Débloquable si le défi actuel est fait après 22h
          conditionMet = streak >= 1 && hour >= 22;
          break;
      }

      if (conditionMet) {
        await db.unlockBadge(baseBadge.id, baseBadge);
        final unlockedBadge = baseBadge.copyWith(unlockedAt: now);
        newlyUnlocked.add(unlockedBadge);
      }
    }

    // Afficher les dialogues de déblocage l'un après l'autre
    if (newlyUnlocked.isNotEmpty && context.mounted) {
      for (final badge in newlyUnlocked) {
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (c) => BadgeUnlockedDialog(badge: badge),
        );
      }
    }

    return newlyUnlocked;
  }

}
