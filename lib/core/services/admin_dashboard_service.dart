import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/social_post.dart';
import 'admin_moderation_service.dart';
import 'smart_cache.dart';

class AdminMemberRecord {
  final String id;
  final String username;
  final String role; // student | teacher | admin
  final String? schoolLevel;
  final String? phone;
  final String? avatarUrl;
  final bool isVerified;
  final String? preferredLanguage;
  final DateTime createdAt;
  final int aiTokensToday;
  final int aiCoursesToday;

  const AdminMemberRecord({
    required this.id,
    required this.username,
    required this.role,
    this.schoolLevel,
    this.phone,
    this.avatarUrl,
    this.isVerified = false,
    this.preferredLanguage,
    required this.createdAt,
    this.aiTokensToday = 0,
    this.aiCoursesToday = 0,
  });

  factory AdminMemberRecord.fromRow(Map<String, dynamic> row) {
    final quota = row['ai_pro_quota'];
    int tokens = 0;
    int courses = 0;
    if (quota is Map) {
      final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
      if (quota['date']?.toString() == today) {
        tokens = (quota['chat_tokens'] as num?)?.toInt() ?? 0;
        courses = (quota['courses'] as num?)?.toInt() ?? 0;
      }
    }
    final rawName = (row['username'] as String?)?.trim() ?? '';
    final role = (row['role'] as String?)?.trim().isNotEmpty == true
        ? row['role'].toString().trim()
        : 'student';
    return AdminMemberRecord(
      id: row['id']?.toString() ?? '',
      username: rawName.isNotEmpty ? rawName : 'Apprenant',
      role: role,
      schoolLevel: (row['school_level'] as String?)?.trim(),
      phone: (row['phone'] as String?)?.trim(),
      avatarUrl: (row['avatar_url'] as String?)?.trim(),
      isVerified:
          (row['is_verified'] as bool?) == true ||
          role == 'teacher' ||
          role == 'admin',
      preferredLanguage: (row['preferred_language'] as String?)?.trim(),
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now(),
      aiTokensToday: tokens,
      aiCoursesToday: courses,
    );
  }
}

class AdminPostRecord {
  final SocialPost post;
  final String authorRole;
  final int reportCount;
  final int pendingReportCount;

  const AdminPostRecord({
    required this.post,
    this.authorRole = 'student',
    this.reportCount = 0,
    this.pendingReportCount = 0,
  });
}

class AdminReleaseRecord {
  final String id;
  final int versionCode;
  final String versionName;
  final String title;
  final String notes;
  final String? apkUrl;
  final String? windowsUrl;
  final bool forceUpdate;
  final bool isPublished;
  final DateTime? publishedAt;
  final DateTime createdAt;

  const AdminReleaseRecord({
    required this.id,
    required this.versionCode,
    required this.versionName,
    required this.title,
    required this.notes,
    this.apkUrl,
    this.windowsUrl,
    this.forceUpdate = false,
    this.isPublished = false,
    this.publishedAt,
    required this.createdAt,
  });

  factory AdminReleaseRecord.fromRow(Map<String, dynamic> row) {
    return AdminReleaseRecord(
      id: row['id']?.toString() ?? '',
      versionCode: (row['version_code'] as num?)?.toInt() ?? 0,
      versionName: (row['version_name'] as String?)?.trim() ?? '',
      title: (row['title'] as String?)?.trim() ?? '',
      notes: (row['notes'] as String?) ?? '',
      apkUrl: (row['apk_url'] as String?)?.trim(),
      windowsUrl: (row['windows_url'] as String?)?.trim(),
      forceUpdate: (row['force_update'] as bool?) ?? false,
      isPublished: (row['is_published'] as bool?) ?? false,
      publishedAt: row['published_at'] != null
          ? DateTime.tryParse(row['published_at'].toString())
          : null,
      createdAt:
          DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class AdminDailyPoint {
  final DateTime date;
  final int newUsers;
  final int newPosts;

  const AdminDailyPoint({
    required this.date,
    required this.newUsers,
    required this.newPosts,
  });
}

class AdminDashboardSnapshot {
  final int totalUsers;
  final int newUsers7d;
  final int studentsCount;
  final int teachersCount;
  final int adminsCount;
  final int totalPosts;
  final int newPosts7d;
  final int totalComments;
  final int totalReactions;
  final int pendingReportsCount;
  final int totalReportsCount;
  final int pendingTeacherRequestsCount;
  final int pendingSubjectRequestsCount;
  final int publicCoursesCount;
  final int groupsCount;
  final int feedbackCount;
  final int newFeedbackCount;
  final double averageRating;
  final Map<String, int> levelCounts;
  final Map<String, int> languageCounts;
  final List<AdminDailyPoint> dailyActivity7d;
  final List<AdminMemberRecord> members;
  final List<AdminPostRecord> recentPosts;
  final List<AdminReleaseRecord> releases;
  final DateTime fetchedAt;

  const AdminDashboardSnapshot({
    required this.totalUsers,
    required this.newUsers7d,
    required this.studentsCount,
    required this.teachersCount,
    required this.adminsCount,
    required this.totalPosts,
    required this.newPosts7d,
    required this.totalComments,
    required this.totalReactions,
    required this.pendingReportsCount,
    required this.totalReportsCount,
    required this.pendingTeacherRequestsCount,
    this.pendingSubjectRequestsCount = 0,
    required this.publicCoursesCount,
    required this.groupsCount,
    required this.feedbackCount,
    required this.newFeedbackCount,
    required this.averageRating,
    required this.levelCounts,
    required this.languageCounts,
    required this.dailyActivity7d,
    required this.members,
    required this.recentPosts,
    required this.releases,
    required this.fetchedAt,
  });

  int get totalUrgentAlerts =>
      pendingReportsCount +
      pendingTeacherRequestsCount +
      pendingSubjectRequestsCount +
      newFeedbackCount;
}

/// Service central d'administration Ngenou (Cockpit, visiteurs, membres,
/// supervision des publications, versions d'app).
class AdminDashboardService {
  static final SupabaseClient _client = Supabase.instance.client;

  static Future<List<Map<String, dynamic>>> _safeSelect(
    Future<dynamic> query,
  ) async {
    try {
      final res = await query.timeout(const Duration(seconds: 8));
      if (res is List) {
        return res
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Charge un instantané complet du centre d'administration (cache SWR 20 s).
  static Future<AdminDashboardSnapshot> fetchSnapshot({
    bool forceRefresh = false,
  }) async {
    return SmartCache.instance.getOrFetch<AdminDashboardSnapshot>(
      key: 'admin:dashboard:snapshot',
      freshTtl: const Duration(seconds: 20),
      staleTtl: const Duration(minutes: 2),
      forceRefresh: forceRefresh,
      fetcher: () async {
        final results = await Future.wait([
          // 0: profiles (admin RLS allows reading all profiles)
          _safeSelect(
            _client
                .from('profiles')
                .select(
                  'id, username, role, school_level, phone, avatar_url, is_verified, preferred_language, ai_pro_quota, created_at',
                )
                .order('created_at', ascending: false)
                .limit(500),
          ),
          // 1: posts
          _safeSelect(
            _client
                .from('posts')
                .select(
                  'id, author_id, post_type, title, body, media_urls, audience, allow_reshare, linked_course_id, algo_snippet, group_id, created_at',
                )
                .eq('is_deleted', false)
                .order('created_at', ascending: false)
                .limit(200),
          ),
          // 2: post_comments (count + per-post map)
          _safeSelect(
            _client
                .from('post_comments')
                .select('id, post_id')
                .eq('is_deleted', false)
                .limit(2000),
          ),
          // 3: post_reactions
          _safeSelect(
            _client.from('post_reactions').select('post_id').limit(3000),
          ),
          // 4: content_reports
          _safeSelect(
            _client
                .from('content_reports')
                .select('id, target_type, target_id, status')
                .limit(1000),
          ),
          // 5: teacher_requests
          _safeSelect(
            _client.from('teacher_requests').select('id, status').limit(500),
          ),
          // 6: teacher_courses
          _safeSelect(
            _client
                .from('teacher_courses')
                .select('id, is_published')
                .eq('is_published', true)
                .limit(500),
          ),
          // 7: groups
          _safeSelect(_client.from('groups').select('id').limit(500)),
          // 8: app_feedback
          _safeSelect(
            _client.from('app_feedback').select('id, rating, status').limit(500),
          ),
          // 9: app_releases
          _safeSelect(
            _client
                .from('app_releases')
                .select('*')
                .order('version_code', ascending: false)
                .limit(30),
          ),
          // 10: catalog_subject_requests
          _safeSelect(
            _client
                .from('catalog_subject_requests')
                .select('id, status')
                .eq('status', 'pending')
                .limit(200),
          ),
        ]);

        final profileRows = results[0];
        final postRows = results[1];
        final commentRows = results[2];
        final reactionRows = results[3];
        final reportRows = results[4];
        final teacherReqRows = results[5];
        final courseRows = results[6];
        final groupRows = results[7];
        final feedbackRows = results[8];
        final releaseRows = results[9];
        final pendingSubjectReqRows = results[10];

        // Membres & répartitions
        var members = profileRows.map(AdminMemberRecord.fromRow).toList();
        if (members.isEmpty) {
          final fallbackRows = await _safeSelect(
            _client
                .from('public_profiles')
                .select(
                  'id, username, role, school_level, avatar_url, is_verified, created_at',
                )
                .order('created_at', ascending: false)
                .limit(500),
          );
          members = fallbackRows.map(AdminMemberRecord.fromRow).toList();
        }

        final memberById = {for (final m in members) m.id: m};

        int studentsCount = 0;
        int teachersCount = 0;
        int adminsCount = 0;
        int newUsers7d = 0;
        final levelCounts = <String, int>{
          'primaire': 0,
          'secondaire': 0,
          'superieur': 0,
        };
        final languageCounts = <String, int>{'fr': 0, 'en': 0};

        final now = DateTime.now().toUtc();
        final todayStart = DateTime.utc(now.year, now.month, now.day);
        final sevenDaysAgo = todayStart.subtract(const Duration(days: 6));

        final dailyUsers = <String, int>{};
        final dailyPosts = <String, int>{};
        String dayKey(DateTime dt) {
          final u = dt.toUtc();
          return '${u.year}-${u.month.toString().padLeft(2, '0')}-${u.day.toString().padLeft(2, '0')}';
        }

        for (final m in members) {
          switch (m.role) {
            case 'admin':
              adminsCount++;
              break;
            case 'teacher':
              teachersCount++;
              break;
            default:
              studentsCount++;
          }
          final lvl = (m.schoolLevel ?? '').toLowerCase();
          if (lvl == 'primaire') {
            levelCounts['primaire'] = (levelCounts['primaire'] ?? 0) + 1;
          } else if (lvl == 'secondaire' || lvl == 'college' || lvl == 'lycee') {
            levelCounts['secondaire'] = (levelCounts['secondaire'] ?? 0) + 1;
          } else if (lvl == 'superieur') {
            levelCounts['superieur'] = (levelCounts['superieur'] ?? 0) + 1;
          }
          final lang = (m.preferredLanguage ?? 'fr').toLowerCase();
          if (lang == 'en') {
            languageCounts['en'] = (languageCounts['en'] ?? 0) + 1;
          } else {
            languageCounts['fr'] = (languageCounts['fr'] ?? 0) + 1;
          }
          final createdUtc = m.createdAt.toUtc();
          if (!createdUtc.isBefore(sevenDaysAgo)) {
            newUsers7d++;
            final k = dayKey(createdUtc);
            dailyUsers[k] = (dailyUsers[k] ?? 0) + 1;
          }
        }

        // Commentaires & réactions par publication
        final commentsByPost = <String, int>{};
        for (final cm in commentRows) {
          final pid = cm['post_id']?.toString() ?? '';
          if (pid.isNotEmpty) {
            commentsByPost[pid] = (commentsByPost[pid] ?? 0) + 1;
          }
        }
        final reactionsByPost = <String, int>{};
        for (final rx in reactionRows) {
          final pid = rx['post_id']?.toString() ?? '';
          if (pid.isNotEmpty) {
            reactionsByPost[pid] = (reactionsByPost[pid] ?? 0) + 1;
          }
        }

        // Signalements par publication
        int pendingReportsCount = 0;
        final reportsByPost = <String, int>{};
        final pendingReportsByPost = <String, int>{};
        for (final rep in reportRows) {
          final status = rep['status']?.toString() ?? '';
          final isPending = status == 'pending';
          if (isPending) pendingReportsCount++;
          if (rep['target_type']?.toString() == 'post') {
            final pid = rep['target_id']?.toString() ?? '';
            if (pid.isNotEmpty) {
              reportsByPost[pid] = (reportsByPost[pid] ?? 0) + 1;
              if (isPending) {
                pendingReportsByPost[pid] =
                    (pendingReportsByPost[pid] ?? 0) + 1;
              }
            }
          }
        }

        // Hydratation des publications récentes
        int newPosts7d = 0;
        final recentPosts = <AdminPostRecord>[];
        for (final row in postRows) {
          final pid = row['id']?.toString() ?? '';
          final authorId = row['author_id']?.toString() ?? '';
          final author = memberById[authorId];
          final post = SocialPost.fromJson(
            row,
            authorName: author?.username ?? 'Apprenant',
            authorAvatarUrl: author?.avatarUrl,
            authorVerified: author?.isVerified ?? false,
            reactionsCount: reactionsByPost[pid] ?? 0,
            commentsCount: commentsByPost[pid] ?? 0,
          );
          final createdUtc = post.createdAt.toUtc();
          if (!createdUtc.isBefore(sevenDaysAgo)) {
            newPosts7d++;
            final k = dayKey(createdUtc);
            dailyPosts[k] = (dailyPosts[k] ?? 0) + 1;
          }
          recentPosts.add(
            AdminPostRecord(
              post: post,
              authorRole: author?.role ?? 'student',
              reportCount: reportsByPost[pid] ?? 0,
              pendingReportCount: pendingReportsByPost[pid] ?? 0,
            ),
          );
        }

        final dailyActivity7d = List<AdminDailyPoint>.generate(7, (i) {
          final day = sevenDaysAgo.add(Duration(days: i));
          final k = dayKey(day);
          return AdminDailyPoint(
            date: day,
            newUsers: dailyUsers[k] ?? 0,
            newPosts: dailyPosts[k] ?? 0,
          );
        });

        final pendingTeachers = teacherReqRows
            .where((r) => r['status']?.toString() == 'pending')
            .length;

        int newFeedbackCount = 0;
        int ratingSum = 0;
        for (final fb in feedbackRows) {
          if (fb['status']?.toString() == 'new') newFeedbackCount++;
          ratingSum += (fb['rating'] as num?)?.toInt() ?? 5;
        }
        final averageRating = feedbackRows.isEmpty
            ? 0.0
            : ratingSum / feedbackRows.length;

        final releases = releaseRows.map(AdminReleaseRecord.fromRow).toList();

        return AdminDashboardSnapshot(
          totalUsers: members.length,
          newUsers7d: newUsers7d,
          studentsCount: studentsCount,
          teachersCount: teachersCount,
          adminsCount: adminsCount,
          totalPosts: postRows.length,
          newPosts7d: newPosts7d,
          totalComments: commentRows.length,
          totalReactions: reactionRows.length,
          pendingReportsCount: pendingReportsCount,
          totalReportsCount: reportRows.length,
          pendingTeacherRequestsCount: pendingTeachers,
          pendingSubjectRequestsCount: pendingSubjectReqRows.length,
          publicCoursesCount: courseRows.length,
          groupsCount: groupRows.length,
          feedbackCount: feedbackRows.length,
          newFeedbackCount: newFeedbackCount,
          averageRating: averageRating,
          levelCounts: levelCounts,
          languageCounts: languageCounts,
          dailyActivity7d: dailyActivity7d,
          members: members,
          recentPosts: recentPosts,
          releases: releases,
          fetchedAt: DateTime.now(),
        );
      },
    );
  }

  /// Compteur léger d'alertes admin en attente pour le badge de navigation.
  static Future<int> fetchAlertBadgeCount({bool forceRefresh = false}) async {
    try {
      return await SmartCache.instance.getOrFetch<int>(
        key: 'admin:alerts:badge',
        freshTtl: const Duration(seconds: 30),
        staleTtl: const Duration(minutes: 2),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final results = await Future.wait([
            _safeSelect(
              _client
                  .from('content_reports')
                  .select('id')
                  .eq('status', 'pending')
                  .limit(100),
            ),
            _safeSelect(
              _client
                  .from('teacher_requests')
                  .select('id')
                  .eq('status', 'pending')
                  .limit(100),
            ),
            _safeSelect(
              _client
                  .from('app_feedback')
                  .select('id')
                  .eq('status', 'new')
                  .limit(100),
            ),
            _safeSelect(
              _client
                  .from('catalog_subject_requests')
                  .select('id')
                  .eq('status', 'pending')
                  .limit(100),
            ),
          ]);
          return results[0].length +
              results[1].length +
              results[2].length +
              results[3].length;
        },
      );
    } catch (_) {
      return 0;
    }
  }

  /// Récupère les profils manquants de visiteurs actuellement en ligne.
  static Future<List<AdminMemberRecord>> fetchMissingOnlineProfiles(
    Iterable<String> userIds,
  ) async {
    final ids = userIds.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return const [];
    final rows = await _safeSelect(
      _client
          .from('public_profiles')
          .select(
            'id, username, role, school_level, avatar_url, is_verified, created_at',
          )
          .inFilter('id', ids),
    );
    return rows.map(AdminMemberRecord.fromRow).toList();
  }

  /// Certifie directement un utilisateur comme enseignant.
  static Future<void> promoteToTeacher(String userId) async {
    await _client
        .from('profiles')
        .update({
          'role': 'teacher',
          'is_verified': true,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', userId);
    SmartCache.instance.invalidatePrefix('profiles:');
    SmartCache.instance.invalidatePrefix('admin:');
  }

  /// Révoque le statut enseignant (le remet en 'student').
  static Future<void> revokeTeacher(String userId, {String reason = ''}) async {
    await AdminModerationService.revokeTeacherRole(
      userId: userId,
      reason: reason,
    );
    SmartCache.instance.invalidatePrefix('admin:');
  }

  /// Suppression douce d'une publication depuis le cockpit admin.
  static Future<void> deletePost(String postId) async {
    await _client.rpc(
      'admin_delete_reported_post',
      params: {'p_post_id': postId},
    );
    SmartCache.instance.invalidatePrefix('posts:');
    SmartCache.instance.invalidatePrefix('admin:');
  }

  /// Crée ou met à jour une version dans `public.app_releases`.
  static Future<void> createOrUpdateRelease({
    String? id,
    required int versionCode,
    required String versionName,
    required String title,
    required String notes,
    String? apkUrl,
    String? windowsUrl,
    required bool forceUpdate,
    required bool isPublished,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final payload = <String, dynamic>{
      'version_code': versionCode,
      'version_name': versionName.trim(),
      'title': title.trim(),
      'notes': notes.trim(),
      'apk_url': (apkUrl != null && apkUrl.trim().isNotEmpty)
          ? apkUrl.trim()
          : null,
      'windows_url': (windowsUrl != null && windowsUrl.trim().isNotEmpty)
          ? windowsUrl.trim()
          : null,
      'force_update': forceUpdate,
      'is_published': isPublished,
      'published_at': isPublished ? nowIso : null,
    };
    try {
      if (id != null && id.isNotEmpty) {
        await _client.from('app_releases').update(payload).eq('id', id);
      } else {
        await _client.from('app_releases').insert(payload);
      }
    } catch (e) {
      // Compatibilité si la colonne `windows_url` n'a pas encore été migrée côté DB
      final msg = e.toString().toLowerCase();
      if (msg.contains('windows_url')) {
        payload.remove('windows_url');
        if (id != null && id.isNotEmpty) {
          await _client.from('app_releases').update(payload).eq('id', id);
        } else {
          await _client.from('app_releases').insert(payload);
        }
      } else {
        rethrow;
      }
    }
    SmartCache.instance.invalidatePrefix('admin:');
    SmartCache.instance.invalidatePrefix('app_update:');
    SmartCache.instance.invalidatePrefix('notifs:');
  }

  static Future<void> toggleReleasePublished(String id, bool isPublished) async {
    await _client
        .from('app_releases')
        .update({
          'is_published': isPublished,
          'published_at': isPublished
              ? DateTime.now().toUtc().toIso8601String()
              : null,
        })
        .eq('id', id);
    SmartCache.instance.invalidatePrefix('admin:');
    SmartCache.instance.invalidatePrefix('app_update:');
    SmartCache.instance.invalidatePrefix('notifs:');
  }

  static Future<void> deleteRelease(String id) async {
    await _client.from('app_releases').delete().eq('id', id);
    SmartCache.instance.invalidatePrefix('admin:');
    SmartCache.instance.invalidatePrefix('app_update:');
    SmartCache.instance.invalidatePrefix('notifs:');
  }
}
