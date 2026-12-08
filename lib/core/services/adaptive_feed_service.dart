import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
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
  static const String _scoresKey = 'ngenou_adaptive_topic_scores_v1';
  static const String _mutedTopicsKey = 'ngenou_adaptive_muted_topics_v1';
  static const String _calmModeKey = 'ngenou_calm_revision_mode_v1';

  static Future<bool> isCalmRevisionMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_calmModeKey) ?? false;
  }

  static Future<void> setCalmRevisionMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_calmModeKey, enabled);
  }

  static Future<Set<String>> getMutedTopics() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_mutedTopicsKey) ?? const []).toSet();
  }

  static Future<void> muteTopic(String topicKey) async {
    final prefs = await SharedPreferences.getInstance();
    final set = (prefs.getStringList(_mutedTopicsKey) ?? const []).toSet();
    set.add(topicKey);
    await prefs.setStringList(_mutedTopicsKey, set.toList());
  }

  static Future<void> unmuteTopic(String topicKey) async {
    final prefs = await SharedPreferences.getInstance();
    final set = (prefs.getStringList(_mutedTopicsKey) ?? const []).toSet();
    set.remove(topicKey);
    await prefs.setStringList(_mutedTopicsKey, set.toList());
  }

  static Future<void> resetAdaptivePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_scoresKey);
    await prefs.remove(_mutedTopicsKey);
  }

  static Future<Map<String, double>> _loadScores() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_scoresKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, (v as num).toDouble()));
    } catch (_) {
      return {};
    }
  }

  /// Enregistre un signal léger avec lissage temporel (pas de bascule brutale).
  static Future<void> recordInteraction(
    PostType type, {
    double delta = 1.0,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final scores = await _loadScores();

    // Lissage progressif : décroissance douce de tous les thèmes existants
    for (final k in scores.keys.toList()) {
      scores[k] = (scores[k]! * 0.85).clamp(0.0, 20.0);
    }
    final key = type.value;
    scores[key] = ((scores[key] ?? 0.0) + delta).clamp(0.0, 20.0);

    await prefs.setString(_scoresKey, jsonEncode(scores));
  }

  /// Classe les publications avec lissage + quota d'exploration anti-bulle (~20 %).
  static Future<List<RankedPost>> rankForYou({
    required List<SocialPost> posts,
    required Set<String> followingIds,
  }) async {
    if (posts.isEmpty) return [];
    final scores = await _loadScores();
    final muted = await getMutedTopics();

    final visible =
        posts.where((p) => !muted.contains(p.postType.value)).toList();
    if (visible.isEmpty) return [];

    // Identifier le thème dominant pour pouvoir proposer des découvertes hors-bulle
    String? topTopic;
    double topVal = 0.0;
    for (final e in scores.entries) {
      if (e.value > topVal) {
        topVal = e.value;
        topTopic = e.key;
      }
    }

    double scoreOf(SocialPost p) {
      final ageHours =
          DateTime.now().difference(p.createdAt).inHours.clamp(0, 240);
      final freshness = (240 - ageHours) / 24.0; // 0..10
      final topicAffinity = scores[p.postType.value] ?? 0.0;
      final followBonus = followingIds.contains(p.authorId) ? 3.5 : 0.0;
      final friendBonus = p.audience == PostAudience.friends ? 4.0 : 0.0;
      return freshness + topicAffinity + followBonus + friendBonus;
    }

    final exploitation = <SocialPost>[];
    final exploration = <SocialPost>[];

    for (final p in visible) {
      final isOutsideBubble =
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
    exploration.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    String reasonFor(SocialPost p, {required bool isExplore}) {
      if (isExplore) {
        return 'Découverte anti-bulle (${p.postType.label}) — pour élargir tes horizons';
      }
      if (p.audience == PostAudience.friends) {
        return 'Publication de ton cercle d\'amis';
      }
      if (followingIds.contains(p.authorId)) {
        return 'Tu suis ${p.authorName}';
      }
      if ((scores[p.postType.value] ?? 0.0) >= 1.5) {
        return 'Basé sur ton intérêt récent pour « ${p.postType.label} »';
      }
      return 'Publication récente de la communauté';
    }

    // Intercaler ~20 % d'exploration (1 carte toutes les 5 cartes)
    final result = <RankedPost>[];
    int expIdx = 0;
    int exploreIdx = 0;
    while (expIdx < exploitation.length || exploreIdx < exploration.length) {
      for (int i = 0; i < 4 && expIdx < exploitation.length; i++) {
        final p = exploitation[expIdx++];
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
      } else if (expIdx < exploitation.length && exploration.isEmpty) {
        final p = exploitation[expIdx++];
        result.add(
          RankedPost(post: p, reasonLabel: reasonFor(p, isExplore: false)),
        );
      }
    }
    return result;
  }
}
