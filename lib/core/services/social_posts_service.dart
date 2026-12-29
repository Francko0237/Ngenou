import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import '../models/social_post.dart';
import '../utils/image_compression_helper.dart';
import 'auth_service.dart';
import 'avatar_cache_service.dart';
import 'cloudflare_r2_media_service.dart';
import 'media_offline_cache_service.dart';
import 'smart_cache.dart';
import 'social_offline_cache.dart';
import 'social_profile_service.dart';

class SocialPostsService {
  static final SupabaseClient _client = Supabase.instance.client;
  static const String _savedCacheKey = 'ngenou_saved_posts_cache_v1';
  static const String _myPostsCacheKey = 'ngenou_my_posts_cache_v1';
  static const String _feedCacheKey = 'ngenou_discover_feed_cache_v1';
  static const String _dataSaverKey = 'ngenou_data_saver_v1';
  static const String _hiddenPostsKey = 'ngenou_hidden_posts_v1';

  static Future<Set<String>> getHiddenPostIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_hiddenPostsKey) ?? const []).toSet();
  }

  static Future<void> hidePostForMe(String postId) async {
    final prefs = await SharedPreferences.getInstance();
    final hidden = (prefs.getStringList(_hiddenPostsKey) ?? const []).toSet();
    hidden.add(postId);
    await prefs.setStringList(_hiddenPostsKey, hidden.toList());
  }

  static Future<void> unhidePostForMe(String postId) async {
    final prefs = await SharedPreferences.getInstance();
    final hidden = (prefs.getStringList(_hiddenPostsKey) ?? const []).toSet();
    hidden.remove(postId);
    await prefs.setStringList(_hiddenPostsKey, hidden.toList());
  }

  static Future<void> unhideAllPosts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_hiddenPostsKey);
  }

  static Future<bool> isDataSaverEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_dataSaverKey) ?? false;
  }

  static Future<void> setDataSaverEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_dataSaverKey, enabled);
  }

  /// Crée une nouvelle publication (avec image optionnelle max 5 Mo).
  static Future<SocialPost> createPost({
    required PostType postType,
    String? title,
    required String body,
    PostAudience audience = PostAudience.public,
    Uint8List? imageBytes,
    String? imageFileName,
    String? linkedCourseId,
    String? algoSnippet,
    String? groupId,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) {
      throw Exception(AppL10n.tr('services.err_login_publish'));
    }

    final mediaUrls = <String>[];
    if (imageBytes != null &&
        imageBytes.isNotEmpty &&
        imageFileName != null &&
        imageFileName.trim().isNotEmpty) {
      final compressed = await ImageCompressionHelper.compressImageBytes(
        imageBytes,
        maxDimension: 1280,
        maxBytes: 450 * 1024,
      );
      final finalBytes = compressed.bytes;
      if (finalBytes.lengthInBytes > 5 * 1024 * 1024) {
        throw Exception(AppL10n.tr('services.err_image_max_5mb'));
      }
      final ext = ImageCompressionHelper.detectExtension(finalBytes);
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
      final baseName = imageFileName.replaceAll(RegExp(r'\.[^.]+$'), '');
      final finalFileName = '$baseName.$safeExt';
      String publicUrl;
      try {
        publicUrl = await CloudflareR2MediaService.uploadPostImage(
          bytes: finalBytes,
          fileName: finalFileName,
          contentType: contentType,
        );
      } on CloudflareR2TransientException {
        // Secours automatique Supabase Storage si Cloudflare R2 est indisponible.
        final path =
            '${user.id}/post_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

        await _client.storage.from('post-media').uploadBinary(
              path,
              finalBytes,
              fileOptions: FileOptions(contentType: contentType, upsert: false),
            );
        publicUrl = _client.storage.from('post-media').getPublicUrl(path);
      }
      mediaUrls.add(publicUrl);
      await MediaOfflineCacheService.instance.saveBytes(
        publicUrl,
        finalBytes,
        fileName: imageFileName,
      );
    }

    final row = await _client
        .from('posts')
        .insert({
          'author_id': user.id,
          'post_type': postType.value,
          if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
          'body': body.trim(),
          'media_urls': mediaUrls,
          'audience': audience.value,
          'allow_reshare': audience == PostAudience.public,
          if (groupId != null && groupId.isNotEmpty) 'group_id': groupId,
          if (linkedCourseId != null && linkedCourseId.isNotEmpty)
            'linked_course_id': linkedCourseId,
          if (algoSnippet != null && algoSnippet.trim().isNotEmpty)
            'algo_snippet': algoSnippet.trim(),
        })
        .select()
        .single();

    final profile = await SocialProfileService.fetchPublicProfile(user.id);
    final created = SocialPost.fromJson(
      row,
      authorName: profile?.username ?? await AuthService.getUsername(),
      authorAvatarUrl: profile?.avatarUrl,
      authorVerified: profile?.isVerified ?? false,
    );
    SmartCache.instance.invalidatePrefix('posts:public_feed');
    SmartCache.instance.invalidatePrefix('posts:author:');
    if (groupId != null && groupId.isNotEmpty) {
      SmartCache.instance.invalidatePrefix('posts:group:$groupId');
    }
    return created;
  }

  /// Hydrate une liste de lignes brutes `posts` avec profils, compteurs & état utilisateur.
  static Future<List<SocialPost>> _hydratePosts(
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return [];

    final postIds = rows.map((r) => r['id'].toString()).toList();
    final authorIds =
        rows.map((r) => r['author_id'].toString()).toSet().toList();
    final currentUid = AuthService.currentUser?.id;

    // Charger profils publics, réactions, commentaires et favoris en parallèle
    final profilesFuture = _client
        .from('public_profiles')
        .select('id, username, avatar_url, is_verified')
        .inFilter('id', authorIds);
    final reactionsFuture = _client
        .from('post_reactions')
        .select('post_id, user_id, reaction_type')
        .inFilter('post_id', postIds);
    final commentsFuture = _client
        .from('post_comments')
        .select('post_id')
        .inFilter('post_id', postIds)
        .eq('is_deleted', false);
    final savedFuture = currentUid == null
        ? Future.value(<dynamic>[])
        : _client
            .from('saved_posts')
            .select('post_id')
            .eq('user_id', currentUid)
            .inFilter('post_id', postIds);

    final results = await Future.wait([
      profilesFuture,
      reactionsFuture,
      commentsFuture,
      savedFuture,
    ]);

    final profileById = <String, Map<String, dynamic>>{};
    for (final p in results[0]) {
      profileById[p['id'].toString()] = p;
    }

    final reactionCounts = <String, int>{};
    final myReactions = <String, ReactionType>{};
    for (final r in results[1]) {
      final pid = r['post_id'].toString();
      reactionCounts[pid] = (reactionCounts[pid] ?? 0) + 1;
      if (currentUid != null && r['user_id'].toString() == currentUid) {
        final rt = ReactionType.fromValue(r['reaction_type'] as String?);
        if (rt != null) myReactions[pid] = rt;
      }
    }

    final commentCounts = <String, int>{};
    for (final c in results[2]) {
      final pid = c['post_id'].toString();
      commentCounts[pid] = (commentCounts[pid] ?? 0) + 1;
    }

    final savedIds = <String>{};
    for (final s in results[3]) {
      savedIds.add(s['post_id'].toString());
    }

    return rows.map((row) {
      final pid = row['id'].toString();
      final aid = row['author_id'].toString();
      final prof = profileById[aid];
      return SocialPost.fromJson(
        row,
        authorName: prof?['username'] as String? ?? 'Apprenant',
        authorAvatarUrl: prof?['avatar_url'] as String?,
        authorVerified: (prof?['is_verified'] as bool?) ?? false,
        reactionsCount: reactionCounts[pid] ?? 0,
        commentsCount: commentCounts[pid] ?? 0,
        myReaction: myReactions[pid],
        isSaved: savedIds.contains(pid),
      );
    }).toList();
  }

  /// Lit immédiatement les publications d'un groupe depuis le cache disque.
  static Future<List<SocialPost>> getCachedGroupPosts(String groupId) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.groupPostsKey(groupId),
    );
    if (raw is! List) return [];
    try {
      final list = raw
          .map((e) => SocialPost.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      for (final p in list) {
        AvatarCacheService.instance.prefetch(p.authorAvatarUrl);
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  /// Récupère les publications internes d'un groupe (avec cache disque hors-ligne).
  static Future<List<SocialPost>> fetchGroupPosts(
    String groupId, {
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    try {
      return await SmartCache.instance.getOrFetch<List<SocialPost>>(
        key: 'posts:group:$groupId:$limit',
        freshTtl: const Duration(seconds: 30),
        staleTtl: const Duration(minutes: 5),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final rows = await _client
              .from('posts')
              .select('*')
              .eq('is_deleted', false)
              .eq('audience', 'group')
              .eq('group_id', groupId)
              .order('created_at', ascending: false)
              .limit(limit)
              .timeout(const Duration(seconds: 6));
          final hydrated = await _hydratePosts(
            List<Map<String, dynamic>>.from(rows),
          );
          await SocialOfflineCache.instance.writeJson(
            SocialOfflineCache.groupPostsKey(groupId),
            hydrated.map((p) => p.toCacheJson()).toList(),
          );
          final dataSaver = await isDataSaverEnabled();
          for (var i = 0; i < hydrated.length; i++) {
            final p = hydrated[i];
            AvatarCacheService.instance.prefetch(p.authorAvatarUrl);
            if (!dataSaver && i < 6 && p.mediaUrls.isNotEmpty) {
              MediaOfflineCacheService.instance.prefetch(p.mediaUrls.first);
            }
          }
          return hydrated;
        },
      );
    } catch (_) {
      return getCachedGroupPosts(groupId);
    }
  }

  /// Lit immédiatement le fil public depuis le cache disque (filtré des posts masqués).
  static Future<List<SocialPost>> getCachedPublicFeed() async {
    final prefs = await SharedPreferences.getInstance();
    final hiddenIds = (prefs.getStringList(_hiddenPostsKey) ?? const []).toSet();
    return _readCachedPosts(
      prefs,
      _feedCacheKey,
    ).where((p) => !hiddenIds.contains(p.id)).toList();
  }

  /// Récupère les publications publiques avec cache mémoire SWR + cache local hors-ligne.
  static Future<List<SocialPost>> fetchPublicFeed({
    int limit = 40,
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final hiddenIds = (prefs.getStringList(_hiddenPostsKey) ?? const []).toSet();
    try {
      final posts = await SmartCache.instance.getOrFetch<List<SocialPost>>(
        key: 'posts:public_feed:$limit',
        freshTtl: const Duration(seconds: 45),
        staleTtl: const Duration(minutes: 10),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final rows = await _client
              .from('posts')
              .select('*')
              .eq('is_deleted', false)
              .inFilter('audience', ['public', 'friends'])
              .order('created_at', ascending: false)
              .limit(limit);

          final hydrated = await _hydratePosts(
            List<Map<String, dynamic>>.from(rows),
          );
          await prefs.setString(
            _feedCacheKey,
            jsonEncode(hydrated.map((p) => p.toCacheJson()).toList()),
          );
          final dataSaver = await isDataSaverEnabled();
          for (var i = 0; i < hydrated.length; i++) {
            final p = hydrated[i];
            AvatarCacheService.instance.prefetch(p.authorAvatarUrl);
            if (!dataSaver && i < 6 && p.mediaUrls.isNotEmpty) {
              MediaOfflineCacheService.instance.prefetch(p.mediaUrls.first);
            }
          }
          return hydrated;
        },
      );
      return posts.where((p) => !hiddenIds.contains(p.id)).toList();
    } catch (_) {
      return _readCachedPosts(
        prefs,
        _feedCacheKey,
      ).where((p) => !hiddenIds.contains(p.id)).toList();
    }
  }

  /// Re-partage sécurisé : uniquement autorisé pour les posts publics.
  static Future<SocialPost> resharePost(SocialPost original) async {
    if (original.audience != PostAudience.public || !original.allowReshare) {
      throw Exception(
        AppL10n.tr('services.err_reshare_restricted'),
      );
    }
    final prefix = original.title != null && original.title!.isNotEmpty
        ? 'Partagé depuis ${original.authorName} — ${original.title}\n\n'
        : 'Partagé depuis ${original.authorName} :\n\n';
    return createPost(
      postType: original.postType,
      title: original.title,
      body: '$prefix${original.body}',
      audience: PostAudience.public,
      linkedCourseId: original.linkedCourseId,
      algoSnippet: original.algoSnippet,
    );
  }

  /// Lit immédiatement les publications d'un auteur depuis le cache disque.
  static Future<List<SocialPost>> getCachedPostsByAuthor(
    String authorId,
  ) async {
    final raw = await SocialOfflineCache.instance.readJson(
      SocialOfflineCache.authorPostsKey(authorId),
    );
    if (raw is List) {
      try {
        return raw
            .map((e) => SocialPost.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {}
    }
    if (AuthService.currentUser?.id == authorId) {
      final prefs = await SharedPreferences.getInstance();
      return _readCachedPosts(prefs, _myPostsCacheKey);
    }
    return [];
  }

  /// Récupère les publications d'un auteur donné (avec cache disque hors-ligne).
  static Future<List<SocialPost>> fetchPostsByAuthor(
    String authorId, {
    bool forceRefresh = false,
  }) async {
    final isMine = AuthService.currentUser?.id == authorId;
    final prefs = await SharedPreferences.getInstance();
    try {
      return await SmartCache.instance.getOrFetch<List<SocialPost>>(
        key: 'posts:author:$authorId',
        freshTtl: const Duration(seconds: 60),
        staleTtl: const Duration(minutes: 10),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final rows = await _client
              .from('posts')
              .select('*')
              .eq('author_id', authorId)
              .eq('is_deleted', false)
              .order('created_at', ascending: false)
              .limit(50)
              .timeout(const Duration(seconds: 6));

          final posts = await _hydratePosts(
            List<Map<String, dynamic>>.from(rows),
          );
          final toPersist = posts.length > 15 ? posts.sublist(0, 15) : posts;
          await SocialOfflineCache.instance.writeJson(
            SocialOfflineCache.authorPostsKey(authorId),
            toPersist.map((p) => p.toCacheJson()).toList(),
          );
          if (isMine) {
            await prefs.setString(
              _myPostsCacheKey,
              jsonEncode(posts.map((p) => p.toCacheJson()).toList()),
            );
          }
          return posts;
        },
      );
    } catch (_) {
      return getCachedPostsByAuthor(authorId);
    }
  }

  /// Récupère les publications enregistrées de l'utilisateur (avec cache hors-ligne).
  static Future<List<SocialPost>> fetchSavedPosts({
    bool forceRefresh = false,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) return [];
    final prefs = await SharedPreferences.getInstance();

    try {
      return await SmartCache.instance.getOrFetch<List<SocialPost>>(
        key: 'posts:saved',
        freshTtl: const Duration(seconds: 60),
        staleTtl: const Duration(minutes: 10),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final savedRows = await _client
              .from('saved_posts')
              .select('post_id, created_at')
              .eq('user_id', user.id)
              .order('created_at', ascending: false);

          final ids = (savedRows as List)
              .map((e) => (e as Map<String, dynamic>)['post_id'].toString())
              .toList();
          if (ids.isEmpty) {
            await prefs.setString(_savedCacheKey, '[]');
            return <SocialPost>[];
          }

          final postRows = await _client
              .from('posts')
              .select('*')
              .inFilter('id', ids)
              .eq('is_deleted', false);

          final hydrated = await _hydratePosts(
            List<Map<String, dynamic>>.from(postRows),
          );
          final byId = {for (final p in hydrated) p.id: p};
          final ordered =
              ids.map((id) => byId[id]).whereType<SocialPost>().toList();

          await prefs.setString(
            _savedCacheKey,
            jsonEncode(ordered.map((p) => p.toCacheJson()).toList()),
          );
          return ordered;
        },
      );
    } catch (_) {
      return _readCachedPosts(prefs, _savedCacheKey);
    }
  }

  static List<SocialPost> _readCachedPosts(
    SharedPreferences prefs,
    String key,
  ) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => SocialPost.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Ajoute/modifie/retire une réaction sur un post.
  static Future<void> setReaction({
    required String postId,
    required ReactionType? current,
    required ReactionType target,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) {
      throw Exception(AppL10n.tr('services.err_login_react'));
    }
    if (current == target) {
      await _client
          .from('post_reactions')
          .delete()
          .eq('post_id', postId)
          .eq('user_id', user.id);
    } else {
      await _client.from('post_reactions').upsert({
        'post_id': postId,
        'user_id': user.id,
        'reaction_type': target.value,
      });
    }
    SmartCache.instance.invalidatePrefix('posts:public_feed');
    SmartCache.instance.invalidatePrefix('posts:group:');
    SmartCache.instance.invalidatePrefix('posts:author:');
  }

  /// Enregistre ou retire un post des favoris hors-ligne.
  static Future<void> toggleSavePost({
    required String postId,
    required bool currentlySaved,
    SocialPost? postForCache,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) {
      throw Exception(AppL10n.tr('services.err_login_save'));
    }
    if (currentlySaved) {
      await _client
          .from('saved_posts')
          .delete()
          .eq('user_id', user.id)
          .eq('post_id', postId);
    } else {
      await _client.from('saved_posts').upsert({
        'user_id': user.id,
        'post_id': postId,
      });
    }

    SmartCache.instance.invalidate('posts:saved');
    SmartCache.instance.invalidatePrefix('posts:public_feed');

    // Mettre à jour le cache local immédiatement si fourni
    if (postForCache != null) {
      final prefs = await SharedPreferences.getInstance();
      final cached = _readCachedPosts(prefs, _savedCacheKey);
      if (currentlySaved) {
        cached.removeWhere((p) => p.id == postId);
      } else {
        cached.removeWhere((p) => p.id == postId);
        cached.insert(0, postForCache.copyWith(isSaved: true));
      }
      await prefs.setString(
        _savedCacheKey,
        jsonEncode(cached.map((p) => p.toCacheJson()).toList()),
      );
    }
  }

  /// Supprime (soft delete) sa propre publication.
  static Future<void> deletePost(String postId) async {
    await _client
        .from('posts')
        .update({'is_deleted': true})
        .eq('id', postId);
    SmartCache.instance.invalidatePrefix('posts:');
  }

  /// Récupère les commentaires d'une publication (cache mémoire SWR + cache disque).
  static Future<List<PostComment>> fetchComments(
    String postId, {
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = 'ngenou_comments_cache_$postId';

    return SmartCache.instance.getOrFetch<List<PostComment>>(
      key: 'posts:comments:$postId',
      freshTtl: const Duration(seconds: 20),
      staleTtl: const Duration(minutes: 5),
      forceRefresh: forceRefresh,
      fetcher: () async {
        final rows = await _client
            .from('post_comments')
            .select('*')
            .eq('post_id', postId)
            .eq('is_deleted', false)
            .order('created_at', ascending: true)
            .timeout(const Duration(seconds: 6));

        final list = List<Map<String, dynamic>>.from(rows);
        if (list.isEmpty) {
          await prefs.setString(cacheKey, '[]');
          return <PostComment>[];
        }

        final commentIds = list.map((c) => c['id'].toString()).toList();
        final authorIds =
            list.map((c) => c['author_id'].toString()).toSet().toList();
        final currentUid = AuthService.currentUser?.id;

        // Requêtes profils et likes en parallèle
        final results = await Future.wait([
          _client
              .from('public_profiles')
              .select('id, username, avatar_url, is_verified')
              .inFilter('id', authorIds)
              .timeout(const Duration(seconds: 6)),
          _client
              .from('post_comment_likes')
              .select('comment_id, user_id')
              .inFilter('comment_id', commentIds)
              .timeout(const Duration(seconds: 6))
              .catchError((_) => <Map<String, dynamic>>[]),
        ]);

        final profMap = {
          for (final p in results[0] as List)
            (p as Map<String, dynamic>)['id'].toString(): p,
        };

        final likeCounts = <String, int>{};
        final likedByMe = <String>{};
        for (final l in results[1] as List) {
          final m = l as Map<String, dynamic>;
          final cid = m['comment_id'].toString();
          likeCounts[cid] = (likeCounts[cid] ?? 0) + 1;
          if (currentUid != null && m['user_id'].toString() == currentUid) {
            likedByMe.add(cid);
          }
        }

        final comments = list.map((row) {
          final cid = row['id'].toString();
          final prof = profMap[row['author_id'].toString()];
          return PostComment.fromJson(
            row,
            authorName: prof?['username'] as String? ?? 'Apprenant',
            authorAvatarUrl: prof?['avatar_url'] as String?,
            authorVerified: (prof?['is_verified'] as bool?) ?? false,
            likesCount: likeCounts[cid] ?? 0,
            isLikedByMe: likedByMe.contains(cid),
          );
        }).toList();

        await prefs.setString(
          cacheKey,
          jsonEncode(
            comments
                .map(
                  (c) => {
                    'id': c.id,
                    'post_id': c.postId,
                    'author_id': c.authorId,
                    'author_name': c.authorName,
                    'author_avatar_url': c.authorAvatarUrl,
                    'author_verified': c.authorVerified,
                    'parent_id': c.parentId,
                    'body': c.body,
                    'created_at': c.createdAt.toIso8601String(),
                    'likes_count': c.likesCount,
                    'is_liked_by_me': c.isLikedByMe,
                  },
                )
                .toList(),
          ),
        );
        return comments;
      },
    );
  }

  /// Lit immédiatement les commentaires en cache local (sans attente réseau).
  static Future<List<PostComment>> getCachedComments(String postId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('ngenou_comments_cache_$postId');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        return PostComment.fromJson(
          m,
          authorName: m['author_name'] as String?,
          authorAvatarUrl: m['author_avatar_url'] as String?,
          authorVerified: (m['author_verified'] as bool?) ?? false,
          likesCount: (m['likes_count'] as num?)?.toInt() ?? 0,
          isLikedByMe: (m['is_liked_by_me'] as bool?) ?? false,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// Modifie le texte d'un de ses propres commentaires.
  static Future<void> updateComment({
    required String commentId,
    required String body,
  }) async {
    await _client
        .from('post_comments')
        .update({'body': body.trim()})
        .eq('id', commentId);
    SmartCache.instance.invalidatePrefix('posts:comments:');
  }

  /// Ajoute ou retire un like sur un commentaire.
  static Future<void> toggleCommentLike({
    required String commentId,
    required bool currentlyLiked,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception(AppL10n.tr('services.err_login_like_comment'));
    if (currentlyLiked) {
      await _client
          .from('post_comment_likes')
          .delete()
          .eq('comment_id', commentId)
          .eq('user_id', uid);
    } else {
      await _client.from('post_comment_likes').upsert({
        'comment_id': commentId,
        'user_id': uid,
      });
    }
    SmartCache.instance.invalidatePrefix('posts:comments:');
  }

  /// Ajoute un commentaire (ou une réponse de niveau 1 via parentId).
  static Future<PostComment> addComment({
    required String postId,
    required String body,
    String? parentId,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) {
      throw Exception(AppL10n.tr('services.err_login_comment'));
    }

    final row = await _client
        .from('post_comments')
        .insert({
          'post_id': postId,
          'author_id': user.id,
          if (parentId != null) 'parent_id': parentId,
          'body': body.trim(),
        })
        .select()
        .single();

    SmartCache.instance.invalidate('posts:comments:$postId');
    SmartCache.instance.invalidatePrefix('posts:public_feed');

    final profile = await SocialProfileService.fetchPublicProfile(user.id);
    return PostComment.fromJson(
      row,
      authorName: profile?.username ?? await AuthService.getUsername(),
      authorAvatarUrl: profile?.avatarUrl,
      authorVerified: profile?.isVerified ?? false,
    );
  }

  /// Signale une publication, un commentaire ou un utilisateur.
  static Future<void> reportContent({
    required String targetType,
    required String targetId,
    required String reason,
    String? details,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) {
      throw Exception(AppL10n.tr('services.err_login_report'));
    }
    await _client.from('content_reports').insert({
      'reporter_id': user.id,
      'target_type': targetType,
      'target_id': targetId,
      'reason': reason,
      if (details != null && details.trim().isNotEmpty)
        'details': details.trim(),
    });
  }

  /// Bloque un utilisateur (ses contenus disparaissent immédiatement).
  static Future<void> blockUser(String blockedUserId) async {
    final user = AuthService.currentUser;
    if (user == null || user.id == blockedUserId) return;
    await _client.from('user_blocks').upsert({
      'blocker_id': user.id,
      'blocked_id': blockedUserId,
    });
    SmartCache.instance.invalidatePrefix('posts:');
  }

  /// Récupère une publication précise par son ID (pour la navigation depuis une notification).
  static Future<SocialPost?> fetchPostById(String postId) async {
    try {
      final row = await _client
          .from('posts')
          .select('*')
          .eq('id', postId)
          .eq('is_deleted', false)
          .maybeSingle()
          .timeout(const Duration(seconds: 6));
      if (row == null) return null;

      final authorId = row['author_id'].toString();
      final prof = await SocialProfileService.fetchPublicProfile(authorId);
      return SocialPost.fromJson(
        row,
        authorName: prof?.username ?? 'Apprenant',
        authorAvatarUrl: prof?.avatarUrl,
        authorVerified: prof?.isVerified ?? false,
      );
    } catch (_) {
      // Fallback depuis le cache du fil public si hors-ligne
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_feedCacheKey);
        if (raw == null || raw.isEmpty) return null;
        final list = jsonDecode(raw) as List;
        for (final item in list) {
          final m = item as Map<String, dynamic>;
          if (m['id']?.toString() == postId) {
            return SocialPost.fromJson(m);
          }
        }
      } catch (_) {}
      return null;
    }
  }
}
