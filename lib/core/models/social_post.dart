import '../localization/app_l10n.dart';

enum PostType {
  discovery('discovery', 'social_models.type_discovery', 'Découverte'),
  question('question', 'social_models.type_question', 'Question'),
  projectShowcase('project_showcase', 'social_models.type_project', 'Projet / Création'),
  discussion('discussion', 'social_models.type_discussion', 'Discussion');

  final String value;
  final String _l10nKey;
  final String _fallback;
  const PostType(this.value, this._l10nKey, this._fallback);

  String get label => AppL10n.trOr(_l10nKey, _fallback);

  static PostType fromValue(String? raw) {
    return PostType.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => PostType.discovery,
    );
  }
}

enum PostAudience {
  public('public', 'social_models.aud_public', 'Public'),
  friends('friends', 'social_models.aud_friends', 'Amis'),
  private('private', 'social_models.aud_private', 'Privé'),
  group('group', 'social_models.aud_group', 'Groupe');

  final String value;
  final String _l10nKey;
  final String _fallback;
  const PostAudience(this.value, this._l10nKey, this._fallback);

  String get label => AppL10n.trOr(_l10nKey, _fallback);

  static PostAudience fromValue(String? raw) {
    return PostAudience.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => PostAudience.public,
    );
  }
}

enum ReactionType {
  useful('useful', 'social_models.react_useful', 'Utile'),
  like('like', 'social_models.react_like', 'J\'aime'),
  bravo('bravo', 'social_models.react_bravo', 'Bravo');

  final String value;
  final String _l10nKey;
  final String _fallback;
  const ReactionType(this.value, this._l10nKey, this._fallback);

  String get label => AppL10n.trOr(_l10nKey, _fallback);

  static ReactionType? fromValue(String? raw) {
    if (raw == null) return null;
    for (final v in ReactionType.values) {
      if (v.value == raw) return v;
    }
    return null;
  }
}

class SocialPost {
  final String id;
  final String authorId;
  final String authorName;
  final String? authorAvatarUrl;
  final bool authorVerified;
  final PostType postType;
  final String? title;
  final String body;
  final List<String> mediaUrls;
  final PostAudience audience;
  final bool allowReshare;
  final String? linkedCourseId;
  final String? algoSnippet;
  final String? groupId;
  final DateTime createdAt;
  final int reactionsCount;
  final int commentsCount;
  final ReactionType? myReaction;
  final bool isSaved;

  const SocialPost({
    required this.id,
    required this.authorId,
    this.authorName = 'Apprenant',
    this.authorAvatarUrl,
    this.authorVerified = false,
    required this.postType,
    this.title,
    required this.body,
    this.mediaUrls = const [],
    required this.audience,
    this.allowReshare = true,
    this.linkedCourseId,
    this.algoSnippet,
    this.groupId,
    required this.createdAt,
    this.reactionsCount = 0,
    this.commentsCount = 0,
    this.myReaction,
    this.isSaved = false,
  });

  factory SocialPost.fromJson(
    Map<String, dynamic> json, {
    String? authorName,
    String? authorAvatarUrl,
    bool authorVerified = false,
    int reactionsCount = 0,
    int commentsCount = 0,
    ReactionType? myReaction,
    bool isSaved = false,
  }) {
    final rawMedia = json['media_urls'];
    final media = rawMedia is List
        ? rawMedia.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];

    return SocialPost(
      id: json['id']?.toString() ?? '',
      authorId: json['author_id']?.toString() ?? '',
      authorName: authorName ?? (json['author_name'] as String?) ?? 'Apprenant',
      authorAvatarUrl: authorAvatarUrl ?? (json['author_avatar_url'] as String?),
      authorVerified:
          authorVerified || ((json['author_verified'] as bool?) ?? false),
      postType: PostType.fromValue(json['post_type'] as String?),
      title: json['title'] as String?,
      body: json['body'] as String? ?? '',
      mediaUrls: media,
      audience: PostAudience.fromValue(json['audience'] as String?),
      allowReshare: (json['allow_reshare'] as bool?) ?? true,
      linkedCourseId: json['linked_course_id']?.toString(),
      algoSnippet: json['algo_snippet'] as String?,
      groupId: json['group_id']?.toString(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      reactionsCount:
          (json['reactions_count'] as num?)?.toInt() ?? reactionsCount,
      commentsCount:
          (json['comments_count'] as num?)?.toInt() ?? commentsCount,
      myReaction:
          myReaction ?? ReactionType.fromValue(json['my_reaction'] as String?),
      isSaved: isSaved || ((json['is_saved'] as bool?) ?? false),
    );
  }

  Map<String, dynamic> toCacheJson() => {
        'id': id,
        'author_id': authorId,
        'author_name': authorName,
        'author_avatar_url': authorAvatarUrl,
        'author_verified': authorVerified,
        'post_type': postType.value,
        'title': title,
        'body': body,
        'media_urls': mediaUrls,
        'audience': audience.value,
        'allow_reshare': allowReshare,
        'linked_course_id': linkedCourseId,
        'algo_snippet': algoSnippet,
        'group_id': groupId,
        'created_at': createdAt.toIso8601String(),
        'reactions_count': reactionsCount,
        'comments_count': commentsCount,
        'my_reaction': myReaction?.value,
        'is_saved': isSaved,
      };

  SocialPost copyWith({
    int? reactionsCount,
    int? commentsCount,
    ReactionType? myReaction,
    bool clearMyReaction = false,
    bool? isSaved,
  }) {
    return SocialPost(
      id: id,
      authorId: authorId,
      authorName: authorName,
      authorAvatarUrl: authorAvatarUrl,
      authorVerified: authorVerified,
      postType: postType,
      title: title,
      body: body,
      mediaUrls: mediaUrls,
      audience: audience,
      allowReshare: allowReshare,
      linkedCourseId: linkedCourseId,
      algoSnippet: algoSnippet,
      groupId: groupId,
      createdAt: createdAt,
      reactionsCount: reactionsCount ?? this.reactionsCount,
      commentsCount: commentsCount ?? this.commentsCount,
      myReaction: clearMyReaction ? null : (myReaction ?? this.myReaction),
      isSaved: isSaved ?? this.isSaved,
    );
  }
}

class PostComment {
  final String id;
  final String postId;
  final String authorId;
  final String authorName;
  final String? authorAvatarUrl;
  final bool authorVerified;
  final String? parentId;
  final String body;
  final DateTime createdAt;
  final int likesCount;
  final bool isLikedByMe;

  const PostComment({
    required this.id,
    required this.postId,
    required this.authorId,
    this.authorName = 'Apprenant',
    this.authorAvatarUrl,
    this.authorVerified = false,
    this.parentId,
    required this.body,
    required this.createdAt,
    this.likesCount = 0,
    this.isLikedByMe = false,
  });

  PostComment copyWith({
    String? body,
    int? likesCount,
    bool? isLikedByMe,
  }) {
    return PostComment(
      id: id,
      postId: postId,
      authorId: authorId,
      authorName: authorName,
      authorAvatarUrl: authorAvatarUrl,
      authorVerified: authorVerified,
      parentId: parentId,
      body: body ?? this.body,
      createdAt: createdAt,
      likesCount: likesCount ?? this.likesCount,
      isLikedByMe: isLikedByMe ?? this.isLikedByMe,
    );
  }

  factory PostComment.fromJson(
    Map<String, dynamic> json, {
    String? authorName,
    String? authorAvatarUrl,
    bool authorVerified = false,
    int likesCount = 0,
    bool isLikedByMe = false,
  }) {
    return PostComment(
      id: json['id']?.toString() ?? '',
      postId: json['post_id']?.toString() ?? '',
      authorId: json['author_id']?.toString() ?? '',
      authorName: authorName ?? 'Apprenant',
      authorAvatarUrl: authorAvatarUrl,
      authorVerified: authorVerified,
      parentId: json['parent_id']?.toString(),
      body: json['body'] as String? ?? '',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      likesCount: likesCount,
      isLikedByMe: isLikedByMe,
    );
  }
}
