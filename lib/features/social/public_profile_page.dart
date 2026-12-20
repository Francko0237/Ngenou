import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../parametres/edit_profile_page.dart';
import 'direct_chat_page.dart';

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

  bool get _isOwnProfile => AuthService.currentUser?.id == widget.userId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      SocialProfileService.fetchPublicProfile(widget.userId),
      SocialProfileService.isFollowing(widget.userId),
      SocialProfileService.fetchPublishedCoursesByTeacher(widget.userId),
      SocialFriendsService.getFriendshipStatus(widget.userId),
    ]);
    if (mounted) {
      final friendRes =
          results[3] as ({FriendshipStatus status, String? friendshipId});
      setState(() {
        _profile = results[0] as PublicProfile?;
        _isFollowing = results[1] as bool;
        _courses = results[2] as List<TeacherCourseItem>;
        _friendStatus = friendRes.status;
        _friendshipId = friendRes.friendshipId;
        _loading = false;
      });
    }
  }

  Future<void> _toggleFollow() async {
    if (_followLoading || _isOwnProfile) return;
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

  String _roleLabel(BuildContext context, PublicProfile p) {
    if (p.role == 'admin') return context.t('social_chat.role_platform_admin');
    if (p.role == 'teacher') {
      return context.t('social_chat.role_verified_teacher');
    }
    return context.t('common.learner_fallback');
  }

  Color _roleColor(PublicProfile p, AppColorTokens c) {
    if (p.role == 'admin') return c.warning;
    if (p.role == 'teacher') return const Color(0xFF9B59B6);
    return c.primary;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final displayName =
        _profile?.username ??
        widget.initialName ??
        context.t('social_chat.profile_fallback');

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(displayName),
        elevation: 0,
        backgroundColor: Colors.transparent,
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
              onRefresh: _loadData,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppBreakpoints.feedMaxWidth + 40,
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    children: [
                      // ── En-tête profil ───────────────────────────────────
                      AppCard(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          children: [
                            UserAvatar(
                              name: _profile!.username,
                              avatarUrl: _profile!.avatarUrl,
                              radius: 42,
                            ),
                            const SizedBox(height: AppSpacing.sm + 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    _profile!.username,
                                    style: context.text.titleLarge,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (_profile!.isVerified) ...[
                                  const SizedBox(width: AppSpacing.xs + 2),
                                  Icon(
                                    Icons.verified_rounded,
                                    size: 20,
                                    color: c.info,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              _roleLabel(context, _profile!),
                              style: context.text.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: _roleColor(_profile!, c),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _statItem(
                                  context.t('social_chat.followers_label'),
                                  _profile!.followersCount,
                                ),
                                const SizedBox(width: 28),
                                _statItem(
                                  context.t('social_chat.following_label'),
                                  _profile!.followingCount,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            if (_isOwnProfile)
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final updated = await Navigator.push<bool>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const EditProfilePage(),
                                    ),
                                  );
                                  if (updated == true) _loadData();
                                },
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: Text(
                                  context.t('social_chat.edit_my_profile'),
                                ),
                              )
                            else
                              Wrap(
                                spacing: AppSpacing.sm + 2,
                                runSpacing: AppSpacing.sm,
                                alignment: WrapAlignment.center,
                                children: [
                                  FilledButton.tonalIcon(
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => DirectChatPage(
                                          otherUser: _profile!,
                                        ),
                                      ),
                                    ).then((_) => _loadData()),
                                    icon: const Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 18,
                                    ),
                                    label: Text(context.t('community.message')),
                                  ),
                                  FilledButton.icon(
                                    onPressed: _followLoading
                                        ? null
                                        : _toggleFollow,
                                    icon: Icon(
                                      _isFollowing
                                          ? Icons.check_rounded
                                          : Icons.rss_feed_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _isFollowing
                                          ? context.t('social_chat.followed_btn')
                                          : context.t('social_chat.follow_btn'),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: _friendLoading
                                        ? null
                                        : _handleFriendAction,
                                    icon: Icon(switch (_friendStatus) {
                                      FriendshipStatus.accepted =>
                                        Icons.how_to_reg_rounded,
                                      FriendshipStatus.pendingSent =>
                                        Icons.hourglass_top_rounded,
                                      FriendshipStatus.pendingReceived =>
                                        Icons.person_add_alt_1_rounded,
                                      FriendshipStatus.none =>
                                        Icons.person_add_outlined,
                                    }, size: 18),
                                    label: Text(switch (_friendStatus) {
                                      FriendshipStatus.accepted => context.t(
                                        'social_chat.friend_btn_accepted',
                                      ),
                                      FriendshipStatus.pendingSent => context.t(
                                        'social_chat.friend_btn_pending_sent',
                                      ),
                                      FriendshipStatus.pendingReceived =>
                                        context.t(
                                          'social_chat.friend_btn_pending_received',
                                        ),
                                      FriendshipStatus.none => context.t(
                                        'social_chat.friend_btn_add',
                                      ),
                                    }),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),

                      // ── Bio ──────────────────────────────────────────────
                      if (_profile!.bio != null &&
                          _profile!.bio!.trim().isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.cardPadding),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t('social_chat.about_section'),
                                style: context.text.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                _profile!.bio!,
                                style: context.text.bodyLarge,
                              ),
                            ],
                          ),
                        ),
                      ],

                      // ── Centres d'intérêt ────────────────────────────────
                      if (_profile!.interests.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.cardPadding),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t('social_chat.interests_section'),
                                style: context.text.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.sm,
                                children: _profile!.interests
                                    .map(
                                      (i) => Chip(
                                        label: Text(i),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                          ),
                        ),
                      ],

                      // ── Cours publiés ────────────────────────────────────
                      if (_courses.isNotEmpty ||
                          _profile!.role == 'teacher' ||
                          _profile!.role == 'admin') ...[
                        const SizedBox(height: AppSpacing.md),
                        AppCard(
                          padding: const EdgeInsets.all(AppSpacing.cardPadding),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.t(
                                  'social_chat.published_courses_count',
                                  {'count': '${_courses.length}'},
                                ),
                                style: context.text.titleSmall,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              if (_courses.isEmpty)
                                Text(
                                  context.t('social_chat.no_published_courses'),
                                  style: context.text.bodyMedium,
                                )
                              else
                                ...(_courses.map((course) {
                                  final isOpening =
                                      _openingCourseId == course.id;
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    onTap: isOpening
                                        ? null
                                        : () => _openPublishedCourse(course),
                                    leading: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: c.primaryContainer,
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.chip,
                                        ),
                                      ),
                                      child: Icon(
                                        Icons.menu_book_rounded,
                                        color: c.primary,
                                        size: 20,
                                      ),
                                    ),
                                    title: Text(
                                      course.titre,
                                      style: context.text.titleSmall?.copyWith(
                                        fontSize: 14,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${course.matiereNom} • ${course.schoolLevel} • ${context.t('social_chat.downloads_short', {'count': '${course.downloadsCount}'})}',
                                      style: context.text.bodySmall,
                                    ),
                                    trailing: isOpening
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Icon(
                                            Icons.chevron_right_rounded,
                                            color: c.textDisabled,
                                          ),
                                  );
                                })),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _statItem(String label, int value) {
    return Column(
      children: [
        Text('$value', style: context.text.titleLarge?.copyWith(fontSize: 18)),
        Text(label, style: context.text.bodySmall),
      ],
    );
  }
}
