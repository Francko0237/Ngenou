import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_post.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/services/admin_moderation_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/avatar_cache_service.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_popup_menu.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/fullscreen_image_viewer.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../parametres/edit_profile_page.dart';
import 'direct_chat_page.dart';
import 'widgets/post_card.dart';
import 'widgets/social_post_card.dart';

class PublicProfilePage extends StatefulWidget {
  final String userId;
  final String? initialName;

  const PublicProfilePage({super.key, required this.userId, this.initialName});

  @override
  State<PublicProfilePage> createState() => _PublicProfilePageState();
}

class _PublicProfilePageState extends State<PublicProfilePage> {
  bool _loading = true;
  bool _followLoading = false;
  bool _friendLoading = false;
  String? _openingCourseId;
  PublicProfile? _profile;
  bool _isFollowing = false;
  FriendshipStatus _friendStatus = FriendshipStatus.none;
  String? _friendshipId;
  List<TeacherCourseItem> _courses = [];
  List<SocialPost> _posts = [];
  int _contentTab = 0; // 0 = Publications, 1 = Cours

  bool get _isOwnProfile => AuthService.currentUser?.id == widget.userId;
  bool get _isAdminViewer => AuthService.cachedRole == 'admin';

  @override
  void initState() {
    super.initState();
    _initOfflineThenLoad();
  }

  Future<void> _initOfflineThenLoad() async {
    await _hydrateOffline();
    if (!mounted) return;
    await _loadData();
  }

  Future<void> _hydrateOffline() async {
    try {
      final results = await Future.wait([
        SocialProfileService.getCachedPublicProfile(widget.userId),
        SocialFriendsService.getCachedFriendshipStatus(widget.userId),
        SocialProfileService.isFollowing(widget.userId),
        SocialPostsService.getCachedPostsByAuthor(widget.userId),
        SocialProfileService.getCachedPublishedCoursesByTeacher(widget.userId),
      ]);
      if (!mounted) return;
      final cachedProfile = results[0] as PublicProfile?;
      final friendRes =
          results[1] as ({FriendshipStatus status, String? friendshipId});
      final following = results[2] as bool;
      final cachedPosts = results[3] as List<SocialPost>;
      final cachedCourses = results[4] as List<TeacherCourseItem>;

      if (cachedProfile != null ||
          cachedPosts.isNotEmpty ||
          cachedCourses.isNotEmpty) {
        setState(() {
          if (cachedProfile != null) _profile = cachedProfile;
          _friendStatus = friendRes.status;
          _friendshipId = friendRes.friendshipId;
          _isFollowing = following;
          if (cachedPosts.isNotEmpty) _posts = cachedPosts;
          if (cachedCourses.isNotEmpty) _courses = cachedCourses;
          _loading = false;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadData({bool forceRefresh = false}) async {
    bool isOnline = true;
    try {
      isOnline = Provider.of<ConnectivityService>(
        context,
        listen: false,
      ).hasConnection;
    } catch (_) {
      isOnline = true;
    }

    if (!isOnline) {
      if (mounted) {
        setState(() {
          _profile ??= (widget.initialName != null &&
                  widget.initialName!.trim().isNotEmpty)
              ? PublicProfile(
                  id: widget.userId,
                  username: widget.initialName!.trim(),
                )
              : null;
          _loading = false;
        });
      }
      return;
    }

    if (_profile == null && mounted) {
      setState(() => _loading = true);
    }

    final results = await Future.wait([
      SocialProfileService.fetchPublicProfile(
        widget.userId,
        forceRefresh: forceRefresh,
      ).catchError((_) => _profile),
      SocialProfileService.isFollowing(
        widget.userId,
      ).catchError((_) => _isFollowing),
      SocialProfileService.fetchPublishedCoursesByTeacher(
        widget.userId,
        forceRefresh: forceRefresh,
      ).catchError((_) => _courses),
      SocialFriendsService.getFriendshipStatus(
        widget.userId,
      ).catchError((_) => (status: _friendStatus, friendshipId: _friendshipId)),
      SocialPostsService.fetchPostsByAuthor(
        widget.userId,
        forceRefresh: forceRefresh,
      ).catchError((_) => _posts),
    ]);
    if (mounted) {
      final friendRes =
          results[3] as ({FriendshipStatus status, String? friendshipId});
      setState(() {
        _profile = (results[0] as PublicProfile?) ?? _profile;
        _isFollowing = results[1] as bool;
        _courses = results[2] as List<TeacherCourseItem>;
        _friendStatus = friendRes.status;
        _friendshipId = friendRes.friendshipId;
        _posts = results[4] as List<SocialPost>;
        _loading = false;
      });
    }
  }

  Future<void> _openAvatarViewer() async {
    final p = _profile;
    final rawUrl = p?.avatarUrl?.trim();
    if (p == null || rawUrl == null || rawUrl.isEmpty) return;

    final lowRes = AvatarCacheService.instance.getCachedSync(rawUrl) ??
        await AvatarCacheService.instance.getExistingThumbBytes(rawUrl);
    final hd = AvatarCacheService.instance.getCachedHdSync(rawUrl) ??
        await AvatarCacheService.instance.getExistingHdBytes(rawUrl);

    if (!mounted) return;
    bool isOnline = true;
    try {
      isOnline = Provider.of<ConnectivityService>(
        context,
        listen: false,
      ).hasConnection;
    } catch (_) {
      isOnline = true;
    }

    // Hors-ligne et aucune miniature/HD disponible : garder l'avatar par défaut
    if (!isOnline && lowRes == null && hd == null) return;

    await FullScreenImageViewer.showProgressiveAvatar(
      context,
      avatarUrl: rawUrl,
      lowResBytes: lowRes,
      heroTag: 'profile_avatar_${p.id}',
    );
  }

  Future<void> _toggleFollow() async {
    if (_followLoading || _isOwnProfile) return;
    if (!requireOnline(context)) return;
    setState(() => _followLoading = true);
    try {
      if (_isFollowing) {
        await SocialProfileService.unfollowUser(widget.userId);
        if (mounted && _profile != null) {
          setState(() {
            _isFollowing = false;
            _profile = _profile!.copyWith(
              followersCount: (_profile!.followersCount - 1).clamp(0, 999999),
            );
          });
        }
      } else {
        await SocialProfileService.followUser(widget.userId);
        if (mounted && _profile != null) {
          setState(() {
            _isFollowing = true;
            _profile = _profile!.copyWith(
              followersCount: _profile!.followersCount + 1,
            );
          });
        }
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _followLoading = false);
    }
  }

  Future<void> _handleFriendAction() async {
    if (_friendLoading || _isOwnProfile) return;
    if (!requireOnline(context)) return;
    setState(() => _friendLoading = true);
    try {
      switch (_friendStatus) {
        case FriendshipStatus.none:
          await SocialFriendsService.sendFriendRequest(widget.userId);
          break;
        case FriendshipStatus.pendingReceived:
          if (_friendshipId != null) {
            await SocialFriendsService.acceptRequest(_friendshipId!);
          }
          break;
        case FriendshipStatus.pendingSent:
        case FriendshipStatus.accepted:
          if (_friendshipId != null) {
            await SocialFriendsService.removeFriendship(_friendshipId!);
          }
          break;
      }
      final updated = await SocialFriendsService.getFriendshipStatus(
        widget.userId,
      );
      if (mounted) {
        setState(() {
          _friendStatus = updated.status;
          _friendshipId = updated.friendshipId;
        });
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _friendLoading = false);
    }
  }

  Future<void> _openPublishedCourse(TeacherCourseItem course) async {
    if (_openingCourseId != null) return;
    final customProvider = context.read<CustomCoursesProvider>();
    final alreadyInstalled = customProvider.modules.any(
      (m) => m.matiere.id == course.matiereId,
    );
    if (alreadyInstalled) {
      context.push('/cours/${course.matiereId}');
      return;
    }
    setState(() => _openingCourseId = course.id);
    try {
      TeacherCoursesService.markAsPublic(course.matiereId);
      final err = await customProvider.importCourse(course.toPackage());
      if (err != null) throw Exception(err);
      await TeacherCoursesService.incrementDownloads(course.id);
      if (mounted) context.push('/cours/${course.matiereId}');
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _openingCourseId = null);
    }
  }

  Future<void> _reportUser() async {
    if (!requireOnline(context)) return;
    String selectedReason = 'Comportement inapproprié';
    final detailsCtrl = TextEditingController();
    final reasons = <MapEntry<String, String>>[
      MapEntry(
        'Comportement inapproprié',
        context.tRead('social_posts.report_reason_inappropriate'),
      ),
      MapEntry(
        'Information fausse / usurpation',
        context.tRead('social_posts.report_reason_misleading'),
      ),
      MapEntry(
        'Harcèlement ou propos toxiques',
        context.tRead('social_posts.report_reason_harassment'),
      ),
      MapEntry(
        'Spam / Publicité',
        context.tRead('social_posts.report_reason_spam'),
      ),
    ];

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(ctx.tRead('social_chat.report_user_title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedReason,
                items: reasons
                    .map(
                      (r) => DropdownMenuItem(
                        value: r.key,
                        child: Text(r.value),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedReason = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: detailsCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: ctx.tRead('social_posts.report_details_label'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tRead('common.cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: ctx.colors.error,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.tRead('social_posts.report_action')),
            ),
          ],
        ),
      ),
    );
    final details = detailsCtrl.text.trim();
    detailsCtrl.dispose();

    if (confirmed != true) return;
    try {
      await SocialPostsService.reportContent(
        targetType: 'user',
        targetId: widget.userId,
        reason: selectedReason,
        details: details.isEmpty ? null : details,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.report_user_sent'),
        );
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _blockUser() async {
    if (!requireOnline(context)) return;
    try {
      await SocialPostsService.blockUser(widget.userId);
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_posts.user_blocked_snack'),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _revokeTeacherRole() async {
    if (!requireOnline(context)) return;
    final p = _profile;
    if (p == null) return;
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('social_chat.revoke_teacher_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ctx.tRead('social_chat.revoke_teacher_body', {
                'name': p.username,
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: ctx.tRead('social_chat.revoke_teacher_reason_label'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('social_chat.revoke_teacher_action')),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();

    if (confirmed != true) return;
    try {
      await AdminModerationService.revokeTeacherRole(
        userId: p.id,
        reason: reason,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.revoke_teacher_success', {
            'name': p.username,
          }),
        );
      }
      await _loadData(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  String _roleLabel(BuildContext context, PublicProfile p) {
    if (p.role == 'admin') return context.t('social_chat.role_platform_admin');
    if (p.role == 'teacher') {
      return context.t('social_chat.role_verified_teacher');
    }
    return context.t('common.learner_fallback');
  }

  AppSemanticTone _roleTone(PublicProfile p) {
    if (p.role == 'admin') return AppSemanticTone.warning;
    if (p.role == 'teacher') return AppSemanticTone.info;
    return AppSemanticTone.neutral;
  }

  String _formatMemberSince(BuildContext context, DateTime? dt) {
    if (dt == null) return '';
    final months = AppL10n.tr('schedule.months_short').split(',');
    final m = months[(dt.month - 1).clamp(0, months.length - 1)];
    return context.t('social_chat.profile_member_since', {
      'date': '$m ${dt.year}',
    });
  }

  Widget _buildStatCell(BuildContext context, String label, int count) {
    final c = context.colors;
    return Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: context.text.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall?.copyWith(
              fontSize: 11.5,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileCard(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = _profile!;
    final showCoursesStat =
        _courses.isNotEmpty || p.role == 'teacher' || p.role == 'admin';
    final memberSince = _formatMemberSince(context, p.createdAt);

    return Container(
      decoration: BoxDecoration(
        color: c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: c.border),
        boxShadow: isDark ? null : AppShadows.cardLight(),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // ── Bannière de couverture sobre + avatar chevauchant ──────────────
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Container(
                height: 88,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      c.primary.withValues(alpha: isDark ? 0.28 : 0.16),
                      c.info.withValues(alpha: isDark ? 0.14 : 0.08),
                    ],
                  ),
                ),
              ),
              Positioned(
                bottom: -38,
                child: MouseRegion(
                  cursor: (p.avatarUrl != null && p.avatarUrl!.trim().isNotEmpty)
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  child: GestureDetector(
                    onTap: _openAvatarViewer,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: c.cardSurface,
                        shape: BoxShape.circle,
                      ),
                      child: Hero(
                        tag: 'profile_avatar_${p.id}',
                        child: UserAvatar(
                          name: p.username,
                          avatarUrl: p.avatarUrl,
                          radius: 40,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 46),

          // ── Identité, rôle & bio ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: Text(
                        p.username,
                        textAlign: TextAlign.center,
                        style: context.text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (p.isVerified) ...[
                      const SizedBox(width: 6),
                      Icon(Icons.verified_rounded, size: 19, color: c.info),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: [
                    AppBadge(
                      label: _roleLabel(context, p),
                      icon: p.role == 'admin'
                          ? Icons.admin_panel_settings_outlined
                          : p.role == 'teacher'
                          ? Icons.school_outlined
                          : Icons.person_outline_rounded,
                      tone: _roleTone(p),
                    ),
                    if (p.schoolLevel != null && p.schoolLevel!.trim().isNotEmpty)
                      AppBadge(
                        label: p.schoolLevel!.trim(),
                        tone: AppSemanticTone.neutral,
                      ),
                  ],
                ),
                if (memberSince.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    memberSince,
                    style: context.text.bodySmall?.copyWith(
                      fontSize: 11.5,
                      color: c.textSecondary,
                    ),
                  ),
                ],
                if (p.bio != null && p.bio!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    p.bio!.trim(),
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(
                      color: c.textPrimary,
                      height: 1.45,
                    ),
                  ),
                ],
                if (p.interests.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: p.interests
                        .map(
                          (i) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: c.subtleSurface,
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              border: Border.all(color: c.border),
                            ),
                            child: Text(
                              i,
                              style: context.text.bodySmall?.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 16),

                // ── Bandeau statistiques ────────────────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 8,
                  ),
                  decoration: BoxDecoration(
                    color: c.subtleSurface,
                    borderRadius: BorderRadius.circular(AppRadius.bubble),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      _buildStatCell(
                        context,
                        context.t('social_chat.followers_label'),
                        p.followersCount,
                      ),
                      Container(width: 1, height: 28, color: c.divider),
                      _buildStatCell(
                        context,
                        context.t('social_chat.following_label'),
                        p.followingCount,
                      ),
                      Container(width: 1, height: 28, color: c.divider),
                      _buildStatCell(
                        context,
                        context.t('social_chat.tab_posts'),
                        _posts.length,
                      ),
                      if (showCoursesStat) ...[
                        Container(width: 1, height: 28, color: c.divider),
                        _buildStatCell(
                          context,
                          context.t('nav.courses'),
                          _courses.length,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Actions ─────────────────────────────────────────────────
                if (_isOwnProfile)
                  AppButton(
                    label: context.t('social_chat.edit_my_profile'),
                    icon: Icons.edit_outlined,
                    variant: AppButtonVariant.outlined,
                    fullWidth: true,
                    onPressed: () async {
                      final updated = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EditProfilePage(),
                        ),
                      );
                      if (updated == true) _loadData(forceRefresh: true);
                    },
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: AppButton(
                              label: _isFollowing
                                  ? context.t('social_chat.followed_btn')
                                  : context.t('social_chat.follow_btn'),
                              icon: _isFollowing
                                  ? Icons.check_rounded
                                  : Icons.rss_feed_rounded,
                              variant: _isFollowing
                                  ? AppButtonVariant.tonal
                                  : AppButtonVariant.primary,
                              loading: _followLoading,
                              onPressed: _followLoading ? null : _toggleFollow,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AppButton(
                              label: context.t('community.message'),
                              icon: Icons.chat_bubble_outline_rounded,
                              variant: AppButtonVariant.tonal,
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => DirectChatPage(otherUser: p),
                                ),
                              ).then((_) => _loadData(forceRefresh: true)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      AppButton(
                        label: switch (_friendStatus) {
                          FriendshipStatus.accepted => context.t(
                            'social_chat.friend_btn_accepted',
                          ),
                          FriendshipStatus.pendingSent => context.t(
                            'social_chat.friend_btn_pending_sent',
                          ),
                          FriendshipStatus.pendingReceived => context.t(
                            'social_chat.friend_btn_pending_received',
                          ),
                          FriendshipStatus.none => context.t(
                            'social_chat.friend_btn_add',
                          ),
                        },
                        icon: switch (_friendStatus) {
                          FriendshipStatus.accepted => Icons.how_to_reg_rounded,
                          FriendshipStatus.pendingSent =>
                            Icons.hourglass_top_rounded,
                          FriendshipStatus.pendingReceived =>
                            Icons.person_add_alt_1_rounded,
                          FriendshipStatus.none => Icons.person_add_outlined,
                        },
                        variant: AppButtonVariant.outlined,
                        fullWidth: true,
                        loading: _friendLoading,
                        onPressed: _friendLoading ? null : _handleFriendAction,
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContentSection(BuildContext context) {
    final c = context.colors;
    final p = _profile!;
    final showCoursesTab =
        _courses.isNotEmpty || p.role == 'teacher' || p.role == 'admin';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showCoursesTab) ...[
          AppTabBar(
            labels: [
              context.t('social_chat.profile_posts_tab', {
                'count': '${_posts.length}',
              }),
              context.t('social_chat.profile_courses_tab', {
                'count': '${_courses.length}',
              }),
            ],
            selectedIndex: _contentTab,
            scrollable: false,
            onChanged: (idx) => setState(() => _contentTab = idx),
          ),
          const SizedBox(height: 14),
        ],
        if (_contentTab == 0 || !showCoursesTab) ...[
          if (_posts.isEmpty)
            PostCard(
              child: AppEmptyState(
                icon: Icons.article_outlined,
                title: context.t('social_chat.profile_posts_tab', {
                  'count': '0',
                }),
                subtitle: context.t('social_chat.profile_no_posts'),
              ),
            )
          else
            ...List.generate(
              _posts.length,
              (i) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: SocialPostCard(
                  post: _posts[i],
                  onPostRemoved: () => _loadData(forceRefresh: true),
                  onAuthorBlocked: (_) => Navigator.pop(context),
                ),
              ),
            ),
        ] else ...[
          if (_courses.isEmpty)
            PostCard(
              child: AppEmptyState(
                icon: Icons.menu_book_outlined,
                title: context.t('social_chat.profile_courses_tab', {
                  'count': '0',
                }),
                subtitle: context.t('social_chat.no_published_courses'),
              ),
            )
          else
            ..._courses.map((course) {
              final isOpening = _openingCourseId == course.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  onTap: isOpening ? null : () => _openPublishedCourse(course),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.primaryContainer,
                          borderRadius: BorderRadius.circular(AppRadius.chip),
                        ),
                        child: Icon(
                          Icons.menu_book_rounded,
                          color: c.primary,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.titre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (course.description.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                course.description.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.text.bodySmall?.copyWith(
                                  color: c.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (isOpening)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          Icons.chevron_right_rounded,
                          color: c.textSecondary,
                        ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDesktop = context.isDesktop;
    final displayName =
        _profile?.username ??
        widget.initialName ??
        context.t('social_chat.profile_fallback');

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: c.divider),
        ),
        title: Text(displayName, style: context.text.titleLarge),
        actions: [
          if (!_isOwnProfile && _profile != null)
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert_rounded, color: c.textPrimary),
              onSelected: (value) {
                if (value == 'report') _reportUser();
                if (value == 'block') _blockUser();
                if (value == 'revoke_teacher') _revokeTeacherRole();
              },
              itemBuilder: (menuCtx) => [
                appPopupMenuItem(
                  context: menuCtx,
                  value: 'report',
                  icon: Icons.flag_outlined,
                  label: menuCtx.tRead('social_chat.report_user_action'),
                  destructive: true,
                ),
                appPopupMenuItem(
                  context: menuCtx,
                  value: 'block',
                  icon: Icons.block_rounded,
                  label: menuCtx.tRead('social_posts.menu_block_user'),
                  destructive: true,
                ),
                if (_isAdminViewer && _profile!.role == 'teacher') ...[
                  appPopupDivider(menuCtx),
                  appPopupMenuItem(
                    context: menuCtx,
                    value: 'revoke_teacher',
                    icon: Icons.person_off_outlined,
                    label: menuCtx.tRead('social_chat.revoke_teacher_action'),
                    destructive: true,
                  ),
                ],
              ],
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _profile == null
          ? Center(
              child: Text(
                context.t('social_chat.profile_not_found'),
                style: context.text.bodyMedium,
              ),
            )
          : RefreshIndicator(
              color: c.primary,
              onRefresh: () => _loadData(forceRefresh: true),
              child: isDesktop
                  ? Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1080),
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 340,
                                child: SingleChildScrollView(
                                  child: _buildProfileCard(context),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.lg),
                              Expanded(
                                child: SingleChildScrollView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  child: _buildContentSection(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: AppBreakpoints.feedMaxWidth,
                        ),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          children: [
                            _buildProfileCard(context),
                            const SizedBox(height: AppSpacing.md),
                            _buildContentSection(context),
                          ],
                        ),
                      ),
                    ),
            ),
    );
  }
}
