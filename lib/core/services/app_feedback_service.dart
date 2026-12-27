import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import 'auth_service.dart';

class AppFeedbackItem {
  final String id;
  final String userId;
  final String username;
  final int rating;
  final String category;
  final String comment;
  final String appPlatform;
  final String status; // new | reviewed | planned | resolved
  final String? adminNote;
  final DateTime createdAt;

  const AppFeedbackItem({
    required this.id,
    required this.userId,
    required this.username,
    required this.rating,
    required this.category,
    required this.comment,
    required this.appPlatform,
    required this.status,
    this.adminNote,
    required this.createdAt,
  });

  factory AppFeedbackItem.fromJson(
    Map<String, dynamic> json, {
    String username = 'Apprenant',
  }) {
    return AppFeedbackItem(
      id: json['id'].toString(),
      userId: json['user_id'].toString(),
      username: username,
      rating: (json['rating'] as num?)?.toInt() ?? 5,
      category: json['category'] as String? ?? 'general',
      comment: json['comment'] as String? ?? '',
      appPlatform: json['app_platform'] as String? ?? '',
      status: json['status'] as String? ?? 'new',
      adminNote: json['admin_note'] as String?,
      createdAt:
          DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now(),
    );
  }
}

class AppFeedbackService {
  static final SupabaseClient _client = Supabase.instance.client;

  static Future<void> submitFeedback({
    required int rating,
    required String category,
    required String comment,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) {
      throw Exception(AppL10n.tr('errors.must_sign_in_feedback'));
    }
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();

    await _client.from('app_feedback').insert({
      'user_id': uid,
      'rating': rating.clamp(1, 5),
      'category': category,
      'comment': comment.trim(),
      'app_platform': platform,
    });
  }

  static Future<List<AppFeedbackItem>> fetchAllFeedback() async {
    final rows = await _client
        .from('app_feedback')
        .select('*')
        .order('created_at', ascending: false)
        .limit(200);

    final list = List<Map<String, dynamic>>.from(rows);
    if (list.isEmpty) return [];

    final uids = list.map((e) => e['user_id'].toString()).toSet().toList();
    final profRows = await _client
        .from('public_profiles')
        .select('id, username')
        .inFilter('id', uids);
    final profMap = {
      for (final p in profRows as List)
        (p as Map<String, dynamic>)['id'].toString():
            (p['username'] as String? ?? 'Apprenant'),
    };

    return list
        .map(
          (e) => AppFeedbackItem.fromJson(
            e,
            username: profMap[e['user_id'].toString()] ?? 'Apprenant',
          ),
        )
        .toList();
  }

  static Future<void> updateStatus({
    required String id,
    required String status,
  }) async {
    await _client
        .from('app_feedback')
        .update({'status': status})
        .eq('id', id);
  }
}
