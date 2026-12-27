import 'package:supabase_flutter/supabase_flutter.dart';
import 'auth_service.dart';
import 'smart_cache.dart';

class MediaSourceItem {
  final String id;
  final String slug;
  final String name;
  final String description;
  final String? logoUrl;
  final List<String> domainTags;
  final String apiType;
  final bool isActive;

  const MediaSourceItem({
    required this.id,
    required this.slug,
    required this.name,
    this.description = '',
    this.logoUrl,
    this.domainTags = const [],
    this.apiType = 'partner',
    this.isActive = false,
  });

  factory MediaSourceItem.fromJson(Map<String, dynamic> json) {
    final rawTags = json['domain_tags'];
    return MediaSourceItem(
      id: json['id']?.toString() ?? '',
      slug: json['slug'] as String? ?? '',
      name: json['name'] as String? ?? '',
      description: json['description'] as String? ?? '',
      logoUrl: json['logo_url'] as String?,
      domainTags: rawTags is List
          ? rawTags.map((e) => e.toString()).toList()
          : const [],
      apiType: json['api_type'] as String? ?? 'partner',
      isActive: (json['is_active'] as bool?) ?? false,
    );
  }
}

class MediaArticleItem {
  final String id;
  final String sourceId;
  final String sourceName;
  final String? sourceLogoUrl;
  final String title;
  final String excerpt;
  final String externalUrl;
  final String domainTag;
  final DateTime publishedAt;

  const MediaArticleItem({
    required this.id,
    required this.sourceId,
    required this.sourceName,
    this.sourceLogoUrl,
    required this.title,
    required this.excerpt,
    required this.externalUrl,
    required this.domainTag,
    required this.publishedAt,
  });
}

class MediaArticleComment {
  final String id;
  final String authorId;
  final String authorName;
  final String body;
  final DateTime createdAt;

  const MediaArticleComment({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.createdAt,
  });
}

class MediaSourcesService {
  static final SupabaseClient _client = Supabase.instance.client;

  static Future<List<MediaArticleItem>> fetchActiveArticles({
    int limit = 15,
    bool forceRefresh = false,
  }) async {
    try {
      return await SmartCache.instance.getOrFetch<List<MediaArticleItem>>(
        key: 'media:active_articles:$limit',
        freshTtl: const Duration(minutes: 10),
        staleTtl: const Duration(hours: 1),
        forceRefresh: forceRefresh,
        fetcher: () async {
          final rows = await _client
              .from('media_articles')
              .select('*, media_sources(name, logo_url, is_active)')
              .order('published_at', ascending: false)
              .limit(limit);

          final items = <MediaArticleItem>[];
          for (final r in rows as List) {
            final src = r['media_sources'] as Map<String, dynamic>?;
            if (src == null || src['is_active'] != true) continue;
            items.add(
              MediaArticleItem(
                id: r['id'].toString(),
                sourceId: r['source_id'].toString(),
                sourceName: src['name'] as String? ?? 'Média partenaire',
                sourceLogoUrl: src['logo_url'] as String?,
                title: r['title'] as String? ?? '',
                excerpt: r['excerpt'] as String? ?? '',
                externalUrl: r['external_url'] as String? ?? '',
                domainTag: r['domain_tag'] as String? ?? 'Tech & Sciences',
                publishedAt: DateTime.tryParse(r['published_at'].toString()) ??
                    DateTime.now(),
              ),
            );
          }
          return items;
        },
      );
    } catch (_) {
      return [];
    }
  }

  static Future<List<MediaArticleComment>> fetchComments(
    String articleId,
  ) async {
    final rows = await _client
        .from('media_article_comments')
        .select('*')
        .eq('article_id', articleId)
        .eq('is_deleted', false)
        .order('created_at', ascending: true);

    final list = List<Map<String, dynamic>>.from(rows);
    if (list.isEmpty) return [];

    final uids = list.map((c) => c['author_id'].toString()).toSet().toList();
    final profs = await _client
        .from('public_profiles')
        .select('id, username')
        .inFilter('id', uids);
    final pMap = {
      for (final p in profs)
        p['id'].toString(): p['username'] as String? ?? 'Apprenant',
    };

    return list.map((c) {
      final aid = c['author_id'].toString();
      return MediaArticleComment(
        id: c['id'].toString(),
        authorId: aid,
        authorName: pMap[aid] ?? 'Apprenant',
        body: c['body'] as String? ?? '',
        createdAt:
            DateTime.tryParse(c['created_at'].toString()) ?? DateTime.now(),
      );
    }).toList();
  }

  static Future<MediaArticleComment> addComment({
    required String articleId,
    required String body,
  }) async {
    final uid = AuthService.currentUser?.id;
    if (uid == null) throw Exception('Connecte-toi pour discuter.');

    final row = await _client
        .from('media_article_comments')
        .insert({
          'article_id': articleId,
          'author_id': uid,
          'body': body.trim(),
        })
        .select()
        .single();

    return MediaArticleComment(
      id: row['id'].toString(),
      authorId: uid,
      authorName: await AuthService.getUsername(),
      body: row['body'] as String? ?? '',
      createdAt:
          DateTime.tryParse(row['created_at'].toString()) ?? DateTime.now(),
    );
  }

  // ── ADMIN SOURCES MÉDIAS ──────────────────────────────────────────────────

  static Future<List<MediaSourceItem>> fetchAllSourcesAdmin() async {
    final rows = await _client
        .from('media_sources')
        .select('*')
        .order('created_at', ascending: false);
    return (rows as List)
        .map((e) => MediaSourceItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  static Future<void> createSourceAdmin({
    required String slug,
    required String name,
    required String description,
    String apiType = 'partner',
  }) async {
    await _client.from('media_sources').insert({
      'slug': slug.trim().toLowerCase(),
      'name': name.trim(),
      'description': description.trim(),
      'api_type': apiType,
      'is_active': true,
    });
  }

  static Future<void> toggleSourceActiveAdmin(
    String sourceId,
    bool isActive,
  ) async {
    await _client
        .from('media_sources')
        .update({'is_active': isActive})
        .eq('id', sourceId);
  }

  static Future<void> publishTestArticleAdmin({
    required String sourceId,
    required String title,
    required String excerpt,
    required String externalUrl,
    String domainTag = 'Tech & Sciences',
  }) async {
    await _client.from('media_articles').insert({
      'source_id': sourceId,
      'title': title.trim(),
      'excerpt': excerpt.trim(),
      'external_url': externalUrl.trim(),
      'domain_tag': domainTag.trim(),
    });
  }
}
