import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';

/// Classes supportées côté serveur (`profiles.school_grade`).
class SchoolGrades {
  SchoolGrades._();

  static const List<String> all = [
    'primaire',
    '6eme',
    '5eme',
    '4eme',
    '3eme',
    '2nde',
    '1ere',
    'terminale',
    'superieur',
  ];

  static const List<String> parentEligible = [
    'primaire',
    '6eme',
    '5eme',
    '4eme',
    '3eme',
  ];

  static String levelForGrade(String grade) {
    if (grade == 'primaire') return 'primaire';
    if (grade == 'superieur') return 'superieur';
    return 'secondaire';
  }

  static bool isEligibleForParent(String? schoolLevel, String? schoolGrade) {
    if (schoolGrade != null && schoolGrade.isNotEmpty) {
      return parentEligible.contains(schoolGrade);
    }
    return schoolLevel == 'primaire';
  }

  static String label(String? grade, {String? fallbackLevel, bool english = false}) {
    final key = switch (grade) {
      'primaire' ||
      '6eme' ||
      '5eme' ||
      '4eme' ||
      '3eme' ||
      '2nde' ||
      '1ere' ||
      'terminale' ||
      'superieur' =>
        'school_grades.$grade',
      _ => switch (fallbackLevel) {
        'primaire' => 'school_grades.primaire',
        'secondaire' || 'college' || 'lycee' => 'school_grades.secondaire',
        'superieur' => 'school_grades.superieur',
        _ => 'school_grades.not_set',
      },
    };
    final fallback = switch (grade) {
      'primaire' => english ? 'Primary' : 'Primaire',
      '6eme' => english ? 'Grade 6' : '6ème',
      '5eme' => english ? 'Grade 7' : '5ème',
      '4eme' => english ? 'Grade 8' : '4ème',
      '3eme' => english ? 'Grade 9' : '3ème',
      '2nde' => english ? 'Grade 10' : '2nde',
      '1ere' => english ? 'Grade 11' : '1ère',
      'terminale' => english ? 'Grade 12' : 'Terminale',
      'superieur' => english ? 'Higher Education' : 'Supérieur',
      _ => switch (fallbackLevel) {
        'primaire' => english ? 'Primary' : 'Primaire',
        'secondaire' || 'college' || 'lycee' => english ? 'Secondary' : 'Secondaire',
        'superieur' => english ? 'Higher Education' : 'Supérieur',
        _ => english ? 'Not set' : 'Non défini',
      },
    };
    return AppL10n.trOr(key, fallback);
  }
}

class LinkedParentItem {
  final String linkId;
  final String parentId;
  final String username;
  final String? avatarUrl;
  final DateTime? createdAt;

  const LinkedParentItem({
    required this.linkId,
    required this.parentId,
    required this.username,
    this.avatarUrl,
    this.createdAt,
  });

  factory LinkedParentItem.fromJson(Map<String, dynamic> json) {
    return LinkedParentItem(
      linkId: json['link_id']?.toString() ?? '',
      parentId: json['parent_id']?.toString() ?? '',
      username: json['username']?.toString() ?? 'Parent',
      avatarUrl: json['avatar_url']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

class ChildOverviewItem {
  final String linkId;
  final String studentId;
  final String username;
  final String? avatarUrl;
  final String? schoolLevel;
  final String? schoolGrade;
  final double avgScorePct;
  final int completedNotions;
  final int totalNotions;
  final int dailyChallengesCount;
  final int completedTasks;
  final int pendingTasks;
  final int badgesCount;
  final int privateCoursesCount;
  final int followingCount;
  final int groupsCount;
  final DateTime? lastActivityAt;

  const ChildOverviewItem({
    required this.linkId,
    required this.studentId,
    required this.username,
    this.avatarUrl,
    this.schoolLevel,
    this.schoolGrade,
    required this.avgScorePct,
    required this.completedNotions,
    required this.totalNotions,
    required this.dailyChallengesCount,
    required this.completedTasks,
    required this.pendingTasks,
    required this.badgesCount,
    required this.privateCoursesCount,
    required this.followingCount,
    required this.groupsCount,
    this.lastActivityAt,
  });

  factory ChildOverviewItem.fromJson(Map<String, dynamic> json) {
    return ChildOverviewItem(
      linkId: json['link_id']?.toString() ?? '',
      studentId: json['student_id']?.toString() ?? '',
      username: json['username']?.toString() ?? 'Élève',
      avatarUrl: json['avatar_url']?.toString(),
      schoolLevel: json['school_level']?.toString(),
      schoolGrade: json['school_grade']?.toString(),
      avgScorePct: (json['avg_score_pct'] as num?)?.toDouble() ?? 0.0,
      completedNotions: (json['completed_notions'] as num?)?.toInt() ?? 0,
      totalNotions: (json['total_notions'] as num?)?.toInt() ?? 0,
      dailyChallengesCount:
          (json['daily_challenges_count'] as num?)?.toInt() ?? 0,
      completedTasks: (json['completed_tasks'] as num?)?.toInt() ?? 0,
      pendingTasks: (json['pending_tasks'] as num?)?.toInt() ?? 0,
      badgesCount: (json['badges_count'] as num?)?.toInt() ?? 0,
      privateCoursesCount:
          (json['private_courses_count'] as num?)?.toInt() ?? 0,
      followingCount: (json['following_count'] as num?)?.toInt() ?? 0,
      groupsCount: (json['groups_count'] as num?)?.toInt() ?? 0,
      lastActivityAt: DateTime.tryParse(
        json['last_activity_at']?.toString() ?? '',
      ),
    );
  }
}

class ChildMonitoringDetail {
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> notions;
  final List<Map<String, dynamic>> scores;
  final List<Map<String, dynamic>> dailySessions;
  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> badges;
  final List<Map<String, dynamic>> privateCourses;
  final List<Map<String, dynamic>> publicCourses;
  final List<Map<String, dynamic>> following;
  final List<Map<String, dynamic>> groups;

  const ChildMonitoringDetail({
    required this.profile,
    required this.notions,
    required this.scores,
    required this.dailySessions,
    required this.tasks,
    required this.badges,
    required this.privateCourses,
    required this.publicCourses,
    required this.following,
    required this.groups,
  });

  factory ChildMonitoringDetail.fromJson(Map<String, dynamic> json) {
    final prog = Map<String, dynamic>.from(json['progression'] as Map? ?? {});
    final courses = Map<String, dynamic>.from(json['courses'] as Map? ?? {});

    List<Map<String, dynamic>> toList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }

    return ChildMonitoringDetail(
      profile: Map<String, dynamic>.from(json['profile'] as Map? ?? {}),
      notions: toList(prog['notions']),
      scores: toList(prog['scores']),
      dailySessions: toList(prog['daily_sessions']),
      tasks: toList(prog['tasks']),
      badges: toList(prog['badges']),
      privateCourses: toList(courses['private_courses']),
      publicCourses: toList(courses['public_courses']),
      following: toList(json['following']),
      groups: toList(json['groups']),
    );
  }
}

class ParentLinkException implements Exception {
  final String code;
  const ParentLinkException(this.code);

  @override
  String toString() => code;
}

class ParentMonitoringService {
  ParentMonitoringService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static String formatStudentCode(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) return raw;
    return '${digits.substring(0, 4)} ${digits.substring(4, 7)} ${digits.substring(7, 10)}';
  }

  static Future<String> regenerateStudentCode() async {
    final res = await _client.rpc('regenerate_student_code');
    return res.toString();
  }

  static Future<List<LinkedParentItem>> getMyLinkedParents() async {
    final res = await _client.rpc('get_my_linked_parents');
    if (res is! List) return const [];
    return res
        .whereType<Map>()
        .map((e) => LinkedParentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<List<ChildOverviewItem>> getChildrenOverview() async {
    final res = await _client.rpc('get_parent_children_overview');
    if (res is! List) return const [];
    return res
        .whereType<Map>()
        .map((e) => ChildOverviewItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  static Future<Map<String, dynamic>> linkChildByCode(String code) async {
    final digits = code.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 10) {
      throw const ParentLinkException('CODE_INVALID');
    }
    try {
      final res = await _client.rpc(
        'link_child_by_student_code',
        params: {'p_code': digits},
      );
      return Map<String, dynamic>.from(res as Map);
    } on PostgrestException catch (e) {
      final msg = e.message;
      for (final known in [
        'CODE_INVALID',
        'CODE_NOT_FOUND',
        'INVALID_STUDENT',
        'GRADE_REQUIRED',
        'GRADE_NOT_ELIGIBLE',
      ]) {
        if (msg.contains(known)) {
          throw ParentLinkException(known);
        }
      }
      rethrow;
    }
  }

  static Future<void> unlinkParentStudent(String linkId) async {
    await _client.rpc(
      'unlink_parent_student',
      params: {'p_link_id': linkId},
    );
  }

  static Future<ChildMonitoringDetail> getChildDetail(String studentId) async {
    final res = await _client.rpc(
      'get_child_monitoring_detail',
      params: {'p_student_id': studentId},
    );
    return ChildMonitoringDetail.fromJson(Map<String, dynamic>.from(res as Map));
  }
}
