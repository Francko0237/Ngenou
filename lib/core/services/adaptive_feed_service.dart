import 'dart:convert';
import 'dart:math' as math;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../localization/app_l10n.dart';
import '../models/social_post.dart';

class RankedPost {
  final SocialPost post;
  final String reasonLabel;
  final bool isExploration;

  const RankedPost({
    required this.post,
    required this.reasonLabel,
    this.isExploration = false,
  });
}

class AdaptiveFeedService {
  static const String _scoresKeyBase = 'ngenou_adaptive_topic_scores_v2';
  static const String _mutedTopicsKeyBase = 'ngenou_adaptive_muted_topics_v2';
  static const String _calmModeKeyBase = 'ngenou_calm_revision_mode_v2';
  static const String _seenPostsKeyBase = 'ngenou_adaptive_seen_posts_v1';

  static String? get _currentUserId =>
      Supabase.instance.client.auth.currentUser?.id;

  static String _scopedKey(String base) =>
      '${base}_${_currentUserId ?? 'anon'}';

  static Future<bool> isCalmRevisionMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_scopedKey(_calmModeKeyBase)) ?? false;
  }

  static Future<void> setCalmRevisionMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_scopedKey(_calmModeKeyBase), enabled);
  }

  static Future<Set<String>> getMutedTopics() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_scopedKey(_mutedTopicsKeyBase)) ?? const [])
        .toSet();
  }

  static Future<void> muteTopic(String topicKey) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _scopedKey(_mutedTopicsKeyBase);
    final set = (prefs.getStringList(key) ?? const []).toSet();
    set.add(topicKey);
    await prefs.setStringList(key, set.toList());
  }

  static Future<void> unmuteTopic(String topicKey) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _scopedKey(_mutedTopicsKeyBase);
    final set = (prefs.getStringList(key) ?? const []).toSet();
    set.remove(topicKey);
    await prefs.setStringList(key, set.toList());
  }

  static Future<void> resetAdaptivePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_scopedKey(_scoresKeyBase));
    await prefs.remove(_scopedKey(_mutedTopicsKeyBase));
    await prefs.remove(_scopedKey(_seenPostsKeyBase));
  }

  static Future<Set<String>> _loadSeenPosts() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_scopedKey(_seenPostsKeyBase)) ?? const [])
        .toSet();
  }

  /// Mémorise les publications déjà vues par cet utilisateur (max 150)
  /// afin de faire remonter les nouveautés lors des prochains chargements.
  static Future<void> markPostsSeen(Iterable<String> postIds) async {
    final incoming = postIds.where((id) => id.isNotEmpty).toList();
    if (incoming.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final key = _scopedKey(_seenPostsKeyBase);
    final current = prefs.getStringList(key) ?? <String>[];
    final merged = <String>[...incoming, ...current.where((id) => !incoming.contains(id))];
    if (merged.length > 150) {
      merged.removeRange(150, merged.length);
    }
    await prefs.setStringList(key, merged);
  }

  static Future<Map<String, double>> _loadScores() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scopedKey(_scoresKeyBase));
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, (v as num).toDouble()));
    } catch (_) {
      return {};
    }
  }

  /// Enregistre un signal léger par utilisateur avec lissage temporel.
  static Future<void> recordInteraction(
    PostType type, {
    double delta = 1.0,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final scores = await _loadScores();

    for (final k in scores.keys.toList()) {
      scores[k] = (scores[k]! * 0.88).clamp(0.0, 20.0);
    }
    final key = type.value;
    scores[key] = ((scores[key] ?? 0.0) + delta).clamp(0.0, 20.0);

    await prefs.setString(_scopedKey(_scoresKeyBase), jsonEncode(scores));
  }

  /// Algorithme personnalisé par utilisateur :
  /// 1. Priorité absolue aux publications que l'utilisateur vient de publier (< 15 min)
  /// 2. Forte prime de fraîcheur pour mettre les nouvelles publications en tête
  /// 3. Affinités personnelles (abonnements, cercle d'amis, thèmes appréciés)
  /// 4. Engagement (utilité, commentaires, média) + pénalité douce sur le déjà-vu
  /// 5. Diversité d'auteurs + ~20 % d'exploration anti-bulle sur les posts plus anciens
  static Future<List<RankedPost>> rankForYou({
    required List<SocialPost> posts,
    required Set<String> followingIds,
    String? currentUserId,
  }) async {
    if (posts.isEmpty) return [];
    final uid = currentUserId ?? _currentUserId;
    final scores = await _loadScores();
    final muted = await getMutedTopics();
    final seenIds = await _loadSeenPosts();

    final visible =
        posts.where((p) => !muted.contains(p.postType.value)).toList();
    if (visible.isEmpty) return [];

    String? topTopic;
    double topVal = 0.0;
    for (final e in scores.entries) {
      if (e.value > topVal) {
        topVal = e.value;
        topTopic = e.key;
      }
    }

    final now = DateTime.now();

    double freshnessScore(Duration age) {
      final mins = age.inMinutes.clamp(0, 60 * 24 * 30);
      if (mins <= 30) return 26.0;
      if (mins <= 120) return 20.0;
      if (mins <= 360) return 15.0;
      if (mins <= 1440) return 11.0;
      if (mins <= 4320) return 6.0;
      final days = mins / 1440.0;
      return math.max(0.0, 4.5 - (days * 0.35));
    }

    double scoreOf(SocialPost p) {
      final age = now.difference(p.createdAt);
      final isJustPublishedByMe =
          uid != null && p.authorId == uid && age.inMinutes <= 15;
      if (isJustPublishedByMe) {
        return 1000.0 + (15 - age.inMinutes.clamp(0, 15));
      }

      final freshness = freshnessScore(age);
      final topicAffinity = ((scores[p.postType.value] ?? 0.0) * 0.6).clamp(
        0.0,
        12.0,
      );
      final followBonus = followingIds.contains(p.authorId) ? 5.0 : 0.0;
      final friendBonus = p.audience == PostAudience.friends ? 6.0 : 0.0;
      final engagement =
          (math.min(p.reactionsCount, 30) * 0.15) +
          (math.min(p.commentsCount, 20) * 0.25);
      final mediaBonus = p.mediaUrls.isNotEmpty ? 1.2 : 0.0;

      // Léger recul des posts déjà vus (> 30 min) pour laisser passer la nouveauté
      final seenPenalty =
          (seenIds.contains(p.id) && age.inMinutes > 30) ? -6.0 : 0.0;

      return freshness +
          topicAffinity +
          followBonus +
          friendBonus +
          engagement +
          mediaBonus +
          seenPenalty;
    }

    final exploitation = <SocialPost>[];
    final exploration = <SocialPost>[];

    for (final p in visible) {
      final ageHours = now.difference(p.createdAt).inHours;
      final isFresh = ageHours < 6 || (uid != null && p.authorId == uid);
      final isOutsideBubble =
          !isFresh &&
          topTopic != null &&
          p.postType.value != topTopic &&
          !followingIds.contains(p.authorId) &&
          p.audience == PostAudience.public;
      if (isOutsideBubble) {
        exploration.add(p);
      } else {
        exploitation.add(p);
      }
    }

    exploitation.sort((a, b) => scoreOf(b).compareTo(scoreOf(a)));
    exploration.sort((a, b) => scoreOf(b).compareTo(scoreOf(a)));

    // Diversité : éviter plus de 2 posts consécutifs du même auteur
    final diversified = <SocialPost>[];
    final remaining = List<SocialPost>.from(exploitation);
    while (remaining.isNotEmpty) {
      int pickIdx = 0;
      if (diversified.length >= 2) {
        final last1 = diversified[diversified.length - 1].authorId;
        final last2 = diversified[diversified.length - 2].authorId;
        if (last1 == last2) {
          final altIdx = remaining.indexWhere((p) => p.authorId != last1);
          if (altIdx != -1) {
            pickIdx = altIdx;
          }
        }
      }
      diversified.add(remaining.removeAt(pickIdx));
    }

    String reasonFor(SocialPost p, {required bool isExplore}) {
      final age = now.difference(p.createdAt);
      if (uid != null && p.authorId == uid && age.inMinutes <= 15) {
        return AppL10n.tr('services.feed_your_new_post');
      }
      if (isExplore) {
        return AppL10n.tr('services.feed_explore_bubble', {'type': p.postType.label});
      }
      if (p.audience == PostAudience.friends) {
        return AppL10n.tr('services.feed_friend_circle');
      }
      if (followingIds.contains(p.authorId)) {
        return AppL10n.tr('services.feed_following', {'author': p.authorName});
      }
      if ((scores[p.postType.value] ?? 0.0) >= 1.5) {
        return AppL10n.tr('services.feed_interest', {'type': p.postType.label});
      }
      if (age.inHours < 6) {
        return AppL10n.tr('services.feed_new_community');
      }
      return AppL10n.tr('services.feed_community');
    }

    // Intercaler ~20 % d'exploration (1 carte toutes les 5 cartes)
    final result = <RankedPost>[];
    int expIdx = 0;
    int exploreIdx = 0;
    while (expIdx < diversified.length || exploreIdx < exploration.length) {
      for (int i = 0; i < 4 && expIdx < diversified.length; i++) {
        final p = diversified[expIdx++];
        result.add(
          RankedPost(post: p, reasonLabel: reasonFor(p, isExplore: false)),
        );
      }
      if (exploreIdx < exploration.length) {
        final p = exploration[exploreIdx++];
        result.add(
          RankedPost(
            post: p,
            reasonLabel: reasonFor(p, isExplore: true),
            isExploration: true,
          ),
        );
      } else if (expIdx < diversified.length && exploration.isEmpty) {
        final p = diversified[expIdx++];
        result.add(
          RankedPost(post: p, reasonLabel: reasonFor(p, isExplore: false)),
        );
      }
    }

    return result;
  }
}
