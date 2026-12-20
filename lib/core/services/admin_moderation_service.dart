import 'package:supabase_flutter/supabase_flutter.dart';
import 'smart_cache.dart';

class ContentReportEntry {
  final String id;
  final String reporterId;
  final String reporterName;
  final String targetType; // post | comment | user
  final String targetId;
  final String reason;
  final String? details;
  final String status; // pending | reviewed | dismissed | action_taken
  final DateTime createdAt;
  final String? adminNote;

  // Contexte hydraté pour faciliter la décision admin
  final String? targetUserId;
  final String? targetUserName;
  final String? targetUserRole;
  final String? targetPostId;
  final String? contentPreview;

  const ContentReportEntry({
    required this.id,
    required this.reporterId,
    required this.reporterName,
    required this.targetType,
    required this.targetId,
    required this.reason,
    this.details,
    required this.status,
    required this.createdAt,
    this.adminNote,
    this.targetUserId,
    this.targetUserName,
    this.targetUserRole,
    this.targetPostId,
    this.contentPreview,
  });

  bool get isPending => status == 'pending';
}

/// Service d'administration pour les signalements (`content_reports`)
/// et la révocation du statut enseignant.
class AdminModerationService {
  static final SupabaseClient _client = Supabase.instance.client;

  /// Liste tous les signalements avec hydratation des auteurs et aperçus.
  static Future<List<ContentReportEntry>> fetchReports({
    bool forceRefresh = false,
  }) async {
    return SmartCache.instance.getOrFetch<List<ContentReportEntry>>(
      key: 'admin:reports:all',
      freshTtl: const Duration(seconds: 25),
      staleTtl: const Duration(minutes: 3),
      forceRefresh: forceRefresh,
      fetcher: () async {
        final rows = await _client
            .from('content_reports')
            .select('*')
            .order('created_at', ascending: false)
            .limit(120);

        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isEmpty) return <ContentReportEntry>[];

        final postIds = list
            .where((r) => r['target_type'] == 'post')
            .map((r) => r['target_id'].toString())
            .toSet()
            .toList();
        final commentIds = list
            .where((r) => r['target_type'] == 'comment')
            .map((r) => r['target_id'].toString())
            .toSet()
            .toList();

        final postMap = <String, Map<String, dynamic>>{};
        final commentMap = <String, Map<String, dynamic>>{};

        if (postIds.isNotEmpty) {
          try {
            final pRows = await _client
                .from('posts')
                .select('id, author_id, title, body, is_deleted')
                .inFilter('id', postIds);
            for (final p in pRows as List) {
              postMap[p['id'].toString()] = Map<String, dynamic>.from(p as Map);
            }
          } catch (_) {}
        }

        if (commentIds.isNotEmpty) {
          try {
            final cRows = await _client
                .from('post_comments')
                .select('id, post_id, author_id, body, is_deleted')
                .inFilter('id', commentIds);
            for (final cm in cRows as List) {
              commentMap[cm['id'].toString()] =
                  Map<String, dynamic>.from(cm as Map);
            }
          } catch (_) {}
        }

        final userIds = <String>{};
        for (final r in list) {
          userIds.add(r['reporter_id'].toString());
          final tType = r['target_type'] as String? ?? '';
          final tId = r['target_id'].toString();
          if (tType == 'user') {
            userIds.add(tId);
          } else if (tType == 'post' && postMap[tId] != null) {
            userIds.add(postMap[tId]!['author_id'].toString());
          } else if (tType == 'comment' && commentMap[tId] != null) {
            userIds.add(commentMap[tId]!['author_id'].toString());
          }
        }

        final profMap = <String, Map<String, dynamic>>{};
        if (userIds.isNotEmpty) {
          try {
            final profs = await _client
                .from('public_profiles')
                .select('id, username, role')
                .inFilter('id', userIds.toList());
            for (final pr in profs as List) {
              profMap[pr['id'].toString()] =
                  Map<String, dynamic>.from(pr as Map);
            }
          } catch (_) {}
        }

        return list.map((r) {
          final reporterId = r['reporter_id'].toString();
          final targetType = r['target_type'] as String? ?? 'post';
          final targetId = r['target_id'].toString();

          String? targetUserId;
          String? targetPostId;
          String? preview;
          if (targetType == 'user') {
            targetUserId = targetId;
          } else if (targetType == 'post') {
            targetPostId = targetId;
            final p = postMap[targetId];
            if (p != null) {
              targetUserId = p['author_id']?.toString();
              final title = (p['title'] as String?)?.trim() ?? '';
              final body = (p['body'] as String?)?.trim() ?? '';
              preview = title.isNotEmpty ? '$title — $body' : body;
            }
          } else if (targetType == 'comment') {
            final cm = commentMap[targetId];
            if (cm != null) {
              targetUserId = cm['author_id']?.toString();
              targetPostId = cm['post_id']?.toString();
              preview = (cm['body'] as String?)?.trim();
            }
          }

          final repProf = profMap[reporterId];
          final tgtProf = targetUserId != null ? profMap[targetUserId] : null;

          return ContentReportEntry(
            id: r['id'].toString(),
            reporterId: reporterId,
            reporterName: repProf?['username'] as String? ?? 'Utilisateur',
            targetType: targetType,
            targetId: targetId,
            reason: r['reason'] as String? ?? '',
            details: r['details'] as String?,
            status: r['status'] as String? ?? 'pending',
            createdAt: r['created_at'] != null
                ? DateTime.tryParse(r['created_at'].toString()) ?? DateTime.now()
                : DateTime.now(),
            adminNote: r['admin_note'] as String?,
            targetUserId: targetUserId,
            targetUserName: tgtProf?['username'] as String?,
            targetUserRole: tgtProf?['role'] as String?,
            targetPostId: targetPostId,
            contentPreview: preview,
          );
        }).toList();
      },
    );
  }

  /// Nombre de signalements en attente (utile pour badge admin).
  static Future<int> fetchPendingReportsCount() async {
    try {
      return await SmartCache.instance.getOrFetch<int>(
        key: 'admin:reports:pending_count',
        freshTtl: const Duration(seconds: 30),
        staleTtl: const Duration(minutes: 2),
        fetcher: () async {
          final rows = await _client
              .from('content_reports')
              .select('id')
              .eq('status', 'pending')
              .limit(100);
          return (rows as List).length;
        },
      );
    } catch (_) {
      return 0;
    }
  }

  /// Met à jour le statut d'un signalement.
  static Future<void> updateReportStatus({
    required String reportId,
    required String status,
    String? adminNote,
  }) async {
    await _client.from('content_reports').update({
      'status': status,
      if (adminNote != null && adminNote.trim().isNotEmpty)
        'admin_note': adminNote.trim(),
      'reviewed_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', reportId);
    SmartCache.instance.invalidatePrefix('admin:reports');
  }

  /// Supprime (soft delete) un post ou commentaire signalé et clôture le signalement.
  static Future<void> deleteReportedContent({
    required String reportId,
    required String targetType,
    required String targetId,
  }) async {
    if (targetType == 'post') {
      await _client.rpc(
        'admin_delete_reported_post',
        params: {'p_post_id': targetId},
      );
    } else if (targetType == 'comment') {
      await _client.rpc(
        'admin_delete_reported_comment',
        params: {'p_comment_id': targetId},
      );
    }
    await updateReportStatus(reportId: reportId, status: 'action_taken');
    SmartCache.instance.invalidatePrefix('posts:');
    SmartCache.instance.invalidatePrefix('admin:reports');
  }

  /// Révoque le statut enseignant d'un utilisateur (le remet en 'student').
  static Future<void> revokeTeacherRole({
    required String userId,
    String reason = '',
  }) async {
    await _client.rpc(
      'admin_revoke_teacher_role',
      params: {
        'p_user_id': userId,
        'p_reason': reason.trim(),
      },
    );
    SmartCache.instance.invalidatePrefix('profiles:');
    SmartCache.instance.invalidatePrefix('admin:');
  }
}
