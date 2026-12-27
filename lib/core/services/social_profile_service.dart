import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/teacher_course_item.dart';
import '../utils/image_compression_helper.dart';
import 'auth_service.dart';
import 'avatar_cache_service.dart';
import 'smart_cache.dart';
import 'social_offline_cache.dart';

class PublicProfile {
  final String id;
  final String username;
  final String? bio;
  final String? avatarUrl;
  final List<String> interests;
  final String role;
  final String? schoolLevel;
  final bool isVerified;
  final DateTime? createdAt;
  final int followersCount;
  final int followingCount;

  const PublicProfile({
    required this.id,
    required this.username,
    this.bio,
    this.avatarUrl,
    this.interests = const [],
    this.role = 'student',
    this.schoolLevel,
    this.isVerified = false,
    this.createdAt,
    this.followersCount = 0,
    this.followingCount = 0,
  });

  factory PublicProfile.fromJson(Map<String, dynamic> json) {
    final rawInterests = json['interests'];
    final interests = rawInterests is List
        ? rawInterests
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList()
        : <String>[];
    final role = json['role'] as String? ?? 'student';
    return PublicProfile(
      id: json['id']?.toString() ?? '',
      username: (json['username'] as String?)?.trim().isNotEmpty == true
          ? (json['username'] as String).trim()
          : 'Apprenant',
      bio: json['bio'] as String?,
      avatarUrl: json['avatar_url'] as String?,
      interests: interests,
      role: role,
      schoolLevel: json['school_level'] as String?,
      isVerified:
          (json['is_verified'] as bool?) ??
          (role == 'teacher' || role == 'admin'),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      followersCount: (json['followers_count'] as num?)?.toInt() ?? 0,
      followingCount: (json['following_count'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'bio': bio,
    'avatar_url': avatarUrl,
    'interests': interests,
    'role': role,
    'school_level': schoolLevel,
    'is_verified': isVerified,
    'created_at': createdAt?.toIso8601String(),
    'followers_count': followersCount,
    'following_count': followingCount,
  };

  PublicProfile copyWith({int? followersCount, int? followingCount}) {
    return PublicProfile(
      id: id,
      username: username,
      bio: bio,
      avatarUrl: avatarUrl,
      interests: interests,
      role: role,
      schoolLevel: schoolLevel,
      isVerified: isVerified,
      createdAt: createdAt,
      followersCount: followersCount ?? this.followersCount,
      followingCount: followingCount ?? this.followingCount,
    );
  }
}

class SocialProfileService {
  static final SupabaseClient _client = Supabase.instance.client;
  static const String _profileCachePrefix = 'ngenou_public_profile_';
  static const String _followingCacheKey = 'ngenou_following_ids_v1';

  static const List<String> suggestedInterests = [
    'Mathématiques',
    'Informatique & Algo',
    'Physique-Chimie',
    'SVT',
    'Français',
    'Anglais',
    'Histoire-Géo',
    'Philosophie',
    'Économie',
    'Sciences & Tech',
  ];

  /// Persiste un profil public en mémoire + disque pour consultation hors-ligne.
  static Future<void> cachePublicProfile(PublicProfile profile) async {
    if (profile.id.isEmpty) return;
    await SocialOfflineCache.instance.writeJson(
      SocialOfflineCache.publicProfileKey(profile.id),
      profile.toJson(),
    );
  }

  /// Persiste plusieurs profils publics en parallèle (amis, contacts, membres).
  static Future<void> cachePublicProfiles(
    Iterable<PublicProfile> profiles,
  ) async {
    final list = profiles.where((p) => p.id.isNotEmpty).toList();
    if (list.isEmpty) return;
    await Future.wait(list.map(cachePublicProfile));
  }

  /// Lit un profil public depuis mémoire ou disque sans appel réseau.
  static Future<PublicProfile?> getCachedPublicProfile(String userId) async {
    final mem = SmartCache.instance.peek<PublicProfile?>('profiles:public:$userId');
    if (mem != null) return mem;

    final disk = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.publicProfileKey(userId),
    );
    if (disk is Map) {
      try {
        return PublicProfile.fromJson(Map<String, dynamic>.from(disk));
      } catch (_) {}
    }

    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('$_profileCachePrefix$userId');
    if (cached != null && cached.isNotEmpty) {
      try {
        return PublicProfile.fromJson(
          jsonDecode(cached) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    return null;
  }

  /// Récupère le profil public depuis `public_profiles` avec cache mémoire SWR + hors-ligne.
  static Future<PublicProfile?> fetchPublicProfile(
    String userId, {
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      return await SmartCache.instance.getOrFetch<PublicProfile?>(
        key: 'profiles:public:$userId',
        freshTtl: const Duration(minutes: 5),
        staleTtl: const Duration(minutes: 30),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final row = await _client
              .from('public_profiles')
              .select('*')
              .eq('id', userId)
              .maybeSingle()
              .timeout(const Duration(seconds: 6));

          if (row != null) {
            final profile = PublicProfile.fromJson(row);
            AvatarCacheService.instance.prefetch(
              profile.avatarUrl,
              persistToDisk: true,
            );
            await cachePublicProfile(profile);
            await prefs.setString(
              '$_profileCachePrefix$userId',
              jsonEncode(profile.toJson()),
            );
            return profile;
          }
          return null;
        },
      );
    } catch (_) {
      // Fallback cache local si hors-ligne
    }

    return getCachedPublicProfile(userId);
  }

  /// Lit les champs publics (bio, interests, avatar_url) de l'utilisateur courant.
  static Future<Map<String, dynamic>> getMyPublicFields({
    bool forceRefresh = false,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) return {};
    try {
      return await SmartCache.instance.getOrFetch<Map<String, dynamic>>(
        key: 'profiles:me_public',
        freshTtl: const Duration(minutes: 3),
        staleTtl: const Duration(minutes: 20),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final row = await _client
              .from('profiles')
              .select('bio, interests, avatar_url')
              .eq('id', user.id)
              .maybeSingle();
          return row ?? <String, dynamic>{};
        },
      );
    } catch (_) {
      return {};
    }
  }

  /// Met à jour la bio, les centres d'intérêt et/ou l'avatar (max 2 Mo).
  static Future<String?> updateMyPublicFields({
    required String bio,
    required List<String> interests,
    Uint8List? avatarBytes,
    String? avatarFileName,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) return null;

    String? newAvatarUrl;
    if (avatarBytes != null &&
        avatarBytes.isNotEmpty &&
        avatarFileName != null &&
        avatarFileName.trim().isNotEmpty) {
      final compressed = await ImageCompressionHelper.compressImageBytes(
        avatarBytes,
        maxDimension: 512,
        maxBytes: 250 * 1024,
      );
      final finalBytes = compressed.bytes;
      if (finalBytes.lengthInBytes > 2 * 1024 * 1024) {
        throw Exception('L\'image d\'avatar ne doit pas dépasser 2 Mo.');
      }

      final ext = compressed.isPng
          ? 'png'
          : avatarFileName.split('.').last.toLowerCase();
      final safeExt = switch (ext) {
        'png' => 'png',
        'webp' => 'webp',
        _ => 'jpg',
      };
      final contentType = switch (safeExt) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final path =
          '${user.id}/avatar_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

      await _client.storage
          .from('avatars')
          .uploadBinary(
            path,
            finalBytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );

      newAvatarUrl = _client.storage.from('avatars').getPublicUrl(path);
    }

    final updates = <String, dynamic>{
      'bio': bio.trim().isEmpty ? null : bio.trim(),
      'interests': interests,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      if (newAvatarUrl != null) 'avatar_url': newAvatarUrl,
    };

    await _client.from('profiles').update(updates).eq('id', user.id);

    // Invalider le cache local et mémoire du profil courant
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_profileCachePrefix${user.id}');
    SmartCache.instance.invalidate('profiles:public:${user.id}');
    SmartCache.instance.invalidate('profiles:me_public');

    // Mettre à jour le cache avatar synchrone pour éviter le flash au prochain démarrage
    if (newAvatarUrl != null) {
      await AuthService.cacheAvatarUrl(newAvatarUrl);
    }

    return newAvatarUrl;
  }

  /// Récupère la liste des IDs suivis par l'utilisateur courant (avec cache SWR).
  static Future<Set<String>> getMyFollowingIds({
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final user = AuthService.currentUser;
    if (user == null) return {};

    try {
      return await SmartCache.instance.getOrFetch<Set<String>>(
        key: 'profiles:following',
        freshTtl: const Duration(minutes: 2),
        staleTtl: const Duration(minutes: 15),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final rows = await _client
              .from('user_follows')
              .select('following_id')
              .eq('follower_id', user.id)
              .timeout(const Duration(seconds: 6));

          final ids = (rows as List)
              .map((r) => r['following_id']?.toString() ?? '')
              .where((id) => id.isNotEmpty)
              .toSet();
          await prefs.setStringList(_followingCacheKey, ids.toList());
          return ids;
        },
      );
    } catch (_) {
      final cached = prefs.getStringList(_followingCacheKey) ?? const [];
      return cached.toSet();
    }
  }

  static Future<bool> isFollowing(String targetUserId) async {
    final ids = await getMyFollowingIds();
    return ids.contains(targetUserId);
  }

  static Future<void> followUser(String targetUserId) async {
    final user = AuthService.currentUser;
    if (user == null) {
      throw Exception('Vous devez être connecté pour suivre un profil.');
    }
    if (user.id == targetUserId) return;

    await _client.from('user_follows').upsert({
      'follower_id': user.id,
      'following_id': targetUserId,
    });

    final prefs = await SharedPreferences.getInstance();
    final cached = (prefs.getStringList(_followingCacheKey) ?? const [])
        .toSet();
    cached.add(targetUserId);
    await prefs.setStringList(_followingCacheKey, cached.toList());
    await prefs.remove('$_profileCachePrefix$targetUserId');
    SmartCache.instance.invalidate('profiles:following');
    SmartCache.instance.invalidate('profiles:public:$targetUserId');
    SmartCache.instance.invalidate('profiles:public:${user.id}');
  }

  static Future<void> unfollowUser(String targetUserId) async {
    final user = AuthService.currentUser;
    if (user == null) return;

    await _client
        .from('user_follows')
        .delete()
        .eq('follower_id', user.id)
        .eq('following_id', targetUserId);

    final prefs = await SharedPreferences.getInstance();
    final cached = (prefs.getStringList(_followingCacheKey) ?? const [])
        .toSet();
    cached.remove(targetUserId);
    await prefs.setStringList(_followingCacheKey, cached.toList());
    await prefs.remove('$_profileCachePrefix$targetUserId');
    SmartCache.instance.invalidate('profiles:following');
    SmartCache.instance.invalidate('profiles:public:$targetUserId');
    SmartCache.instance.invalidate('profiles:public:${user.id}');
  }

  /// Lit immédiatement les cours publiés par un enseignant depuis le cache disque.
  static Future<List<TeacherCourseItem>> getCachedPublishedCoursesByTeacher(
    String teacherId,
  ) async {
    final mem = SmartCache.instance.peek<List<TeacherCourseItem>>(
      'profiles:teacher_courses:$teacherId',
    );
    if (mem != null) return mem;
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.teacherCoursesKey(teacherId),
    );
    if (raw is! List) return [];
    try {
      return raw
          .map(
            (e) =>
                TeacherCourseItem.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Récupère les cours publiés par un enseignant donné (avec cache hors-ligne).
  static Future<List<TeacherCourseItem>> fetchPublishedCoursesByTeacher(
    String teacherId, {
    bool forceRefresh = false,
  }) async {
    try {
      return await SmartCache.instance.getOrFetch<List<TeacherCourseItem>>(
        key: 'profiles:teacher_courses:$teacherId',
        freshTtl: const Duration(minutes: 3),
        staleTtl: const Duration(minutes: 20),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final rows = await _client
              .from('teacher_courses')
              .select('*')
              .eq('teacher_id', teacherId)
              .eq('is_published', true)
              .order('created_at', ascending: false)
              .timeout(const Duration(seconds: 6));

          final courses = (rows as List)
              .map(
                (e) => TeacherCourseItem.fromJson(e as Map<String, dynamic>),
              )
              .toList();
          await SocialOfflineCache.instance.writeJson(
            SocialOfflineCache.teacherCoursesKey(teacherId),
            courses.map((c) => c.toMap()).toList(),
          );
          return courses;
        },
      );
    } catch (_) {
      return getCachedPublishedCoursesByTeacher(teacherId);
    }
  }
}
