import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/custom_course_package.dart';
import 'auth_service.dart';

class ShareRecipient {
  final String id;
  final String username;
  final String? avatarUrl;
  final String role;
  final String? schoolLevel;
  final bool isVerified;
  final bool isFriend;

  const ShareRecipient({
    required this.id,
    required this.username,
    this.avatarUrl,
    required this.role,
    this.schoolLevel,
    required this.isVerified,
    required this.isFriend,
  });

  factory ShareRecipient.fromJson(Map<String, dynamic> json) {
    return ShareRecipient(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? 'Membre',
      avatarUrl: json['avatar_url']?.toString(),
      role: json['role']?.toString() ?? 'student',
      schoolLevel: json['school_level']?.toString(),
      isVerified: json['is_verified'] == true,
      isFriend: json['is_friend'] == true,
    );
  }
}

class SharedCourseRecord {
  final String id;
  final String senderId;
  final String recipientId;
  final String otherName;
  final String? otherAvatarUrl;
  final String otherRole;
  final bool otherVerified;
  final String sourceMatiereId;
  final String courseTitle;
  final String courseDescription;
  final String courseJson;
  final String? note;
  final String status; // pending | imported | declined
  final DateTime createdAt;

  const SharedCourseRecord({
    required this.id,
    required this.senderId,
    required this.recipientId,
    required this.otherName,
    this.otherAvatarUrl,
    required this.otherRole,
    required this.otherVerified,
    required this.sourceMatiereId,
    required this.courseTitle,
    required this.courseDescription,
    required this.courseJson,
    this.note,
    required this.status,
    required this.createdAt,
  });

  SharedCourseRecord copyWith({String? status}) {
    return SharedCourseRecord(
      id: id,
      senderId: senderId,
      recipientId: recipientId,
      otherName: otherName,
      otherAvatarUrl: otherAvatarUrl,
      otherRole: otherRole,
      otherVerified: otherVerified,
      sourceMatiereId: sourceMatiereId,
      courseTitle: courseTitle,
      courseDescription: courseDescription,
      courseJson: courseJson,
      note: note,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }
}

class CourseShareService {
  CourseShareService._();

  static final SupabaseClient _client = Supabase.instance.client;

  static Future<List<ShareRecipient>> searchRecipients({
    String query = '',
    String roleFilter = 'all', // all | student | teacher
  }) async {
    if (!AuthService.isAuthenticated) return const [];
    final res = await _client.rpc(
      'search_share_recipients',
      params: {
        'p_query': query.trim(),
        'p_role_filter': roleFilter,
      },
    );
    if (res is! List) return const [];
    return res
        .whereType<Map>()
        .map((e) => ShareRecipient.fromJson(Map<String, dynamic>.from(e)))
        .where((r) => r.id.isNotEmpty)
        .toList();
  }

  static Future<void> shareCourse({
    required CustomCoursePackage package,
    required String recipientId,
    String? note,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) {
      throw Exception('Vous devez être connecté pour partager un cours.');
    }
    if (uid == recipientId) {
      throw Exception('Vous ne pouvez pas vous partager un cours à vous-même.');
    }

    final cleanJson = jsonEncode(package.toJson());
    final cleanNote = note?.trim();

    await _client.from('shared_courses').insert({
      'sender_id': uid,
      'recipient_id': recipientId,
      'source_matiere_id': package.matiere.id,
      'course_title': package.matiere.nom,
      'course_description': package.matiere.description,
      'course_json': cleanJson,
      if (cleanNote != null && cleanNote.isNotEmpty) 'note': cleanNote,
      'status': 'pending',
    });
  }

  static Future<int> fetchPendingReceivedCount() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return 0;
    try {
      final rows = await _client
          .from('shared_courses')
          .select('id')
          .eq('recipient_id', uid)
          .eq('status', 'pending');
      return (rows as List).length;
    } catch (_) {
      return 0;
    }
  }

  static Future<List<SharedCourseRecord>> fetchReceivedCourses() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return const [];
    final rows = await _client
        .from('shared_courses')
        .select('*')
        .eq('recipient_id', uid)
        .order('created_at', ascending: false);
    return _hydrateRecords(
      List<Map<String, dynamic>>.from(rows as List),
      otherKey: 'sender_id',
    );
  }

  static Future<List<SharedCourseRecord>> fetchSentCourses() async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) return const [];
    final rows = await _client
        .from('shared_courses')
        .select('*')
        .eq('sender_id', uid)
        .order('created_at', ascending: false);
    return _hydrateRecords(
      List<Map<String, dynamic>>.from(rows as List),
      otherKey: 'recipient_id',
    );
  }

  static Future<List<SharedCourseRecord>> _hydrateRecords(
    List<Map<String, dynamic>> rows, {
    required String otherKey,
  }) async {
    if (rows.isEmpty) return const [];
    final ids = rows
        .map((r) => r[otherKey]?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();

    final profilesById = <String, Map<String, dynamic>>{};
    if (ids.isNotEmpty) {
      try {
        final profiles = await _client
            .from('profiles_public')
            .select('id, username, avatar_url, role, is_verified')
            .inFilter('id', ids);
        for (final p in (profiles as List)) {
          final map = Map<String, dynamic>.from(p as Map);
          final id = map['id']?.toString();
          if (id != null && id.isNotEmpty) profilesById[id] = map;
        }
      } catch (_) {}
    }

    return rows.map((r) {
      final otherId = r[otherKey]?.toString() ?? '';
      final p = profilesById[otherId];
      return SharedCourseRecord(
        id: r['id']?.toString() ?? '',
        senderId: r['sender_id']?.toString() ?? '',
        recipientId: r['recipient_id']?.toString() ?? '',
        otherName: p?['username']?.toString() ?? 'Membre',
        otherAvatarUrl: p?['avatar_url']?.toString(),
        otherRole: p?['role']?.toString() ?? 'student',
        otherVerified: p?['is_verified'] == true,
        sourceMatiereId: r['source_matiere_id']?.toString() ?? '',
        courseTitle: r['course_title']?.toString() ?? 'Cours',
        courseDescription: r['course_description']?.toString() ?? '',
        courseJson: r['course_json']?.toString() ?? '{}',
        note: r['note']?.toString(),
        status: r['status']?.toString() ?? 'pending',
        createdAt:
            DateTime.tryParse(r['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );
    }).toList();
  }

  static Future<void> updateStatus(String shareId, String status) async {
    await _client
        .from('shared_courses')
        .update({
          'status': status,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', shareId);
  }

  static Future<void> deleteShare(String shareId) async {
    await _client.from('shared_courses').delete().eq('id', shareId);
  }

  /// Identifiant local déterministe pour isoler un cours reçu en partage
  /// des statistiques/progression de l'expéditeur ou d'anciens imports.
  static String localMatiereIdForShare(SharedCourseRecord record) {
    final cleanShareId = record.id.trim().replaceAll('-', '');
    if (cleanShareId.isNotEmpty) {
      return 'custom_shared_$cleanShareId';
    }
    return 'custom_shared_${record.sourceMatiereId.trim()}';
  }

  /// Retourne l'identifiant local installé si ce cours partagé est déjà téléchargé.
  static String? resolveInstalledMatiereId(
    SharedCourseRecord record,
    Set<String> installedIds,
  ) {
    final deterministicId = localMatiereIdForShare(record);
    if (installedIds.contains(deterministicId)) {
      return deterministicId;
    }
    if (record.status == 'imported' &&
        installedIds.contains(record.sourceMatiereId)) {
      return record.sourceMatiereId;
    }
    return null;
  }

  /// Désérialise le cours partagé et garantit un identifiant unique sans collision
  /// ni exposition publique involontaire avant import dans `Mes cours`.
  static CustomCoursePackage prepareImportablePackage(
    SharedCourseRecord record, {
    required Set<String> existingMatiereIds,
  }) {
    final map = Map<String, dynamic>.from(
      jsonDecode(record.courseJson) as Map,
    );
    final meta = Map<String, dynamic>.from(map['meta'] as Map? ?? {});
    meta['isPublic'] = false;
    map['meta'] = meta;

    final matiere = Map<String, dynamic>.from(map['matiere'] as Map? ?? {});
    var targetId = localMatiereIdForShare(record);
    if (existingMatiereIds.contains(targetId)) {
      final ts = DateTime.now().millisecondsSinceEpoch;
      targetId = '${targetId}_$ts';
    }
    matiere['id'] = targetId;
    map['matiere'] = matiere;

    return CustomCoursePackage.fromJson(map);
  }
}
