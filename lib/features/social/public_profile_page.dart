import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/teacher_courses_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../parametres/edit_profile_page.dart';
import 'direct_chat_page.dart';

class PublicProfilePage extends StatefulWidget {
  final String userId;
  final String? initialName;

  const PublicProfilePage({
    super.key,
    required this.userId,
    this.initialName,
  });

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
      final friendRes = results[3]
          as ({FriendshipStatus status, String? friendshipId});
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
      final updated =
          await SocialFriendsService.getFriendshipStatus(widget.userId);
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
      if (mounted) {
        context.push('/cours/${course.matiereId}');
      }
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    } finally {
      if (mounted) setState(() => _openingCourseId = null);
    }
  }

  String _roleLabel(PublicProfile p) {
    if (p.role == 'admin') return 'Administrateur';
    if (p.role == 'teacher') return 'Enseignant vérifié';
    return 'Apprenant';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final displayName = _profile?.username ?? widget.initialName ?? 'Profil';

    return Scaffold(
      appBar: AppBar(
        title: Text(displayName),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _profile == null
              ? const Center(
                  child: Text('Profil introuvable ou hors-ligne sans cache.'),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          _buildHeaderCard(context, _profile!, isDark, primary),
                          if (_profile!.bio != null &&
                              _profile!.bio!.trim().isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildSectionCard(
                              isDark: isDark,
                              title: 'À propos',
                              child: Text(
                                _profile!.bio!,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  height: 1.45,
                                  color: isDark
                                      ? Colors.white.withValues(alpha: 0.9)
                                      : Colors.black87,
                                ),
                              ),
                            ),
                          ],
                          if (_profile!.interests.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildSectionCard(
                              isDark: isDark,
                              title: 'Centres d\'intérêt',
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _profile!.interests
                                    .map(
                                      (i) => Chip(
                                        label: Text(i),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    )
                                    .toList(),
                              ),
                            ),
                          ],
                          if (_courses.isNotEmpty ||
                              _profile!.role == 'teacher' ||
                              _profile!.role == 'admin') ...[
                            const SizedBox(height: 16),
                            _buildSectionCard(
                              isDark: isDark,
                              title: 'Cours publiés (${_courses.length})',
                              child: _courses.isEmpty
                                  ? Text(
                                      'Aucun cours publié pour le moment.',
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white60
                                            : Colors.black54,
                                      ),
                                    )
                                  : Column(
                                      children: _courses
                                          .map(
                                            (c) {
                                              final isOpening =
                                                  _openingCourseId == c.id;
                                              return ListTile(
                                                contentPadding: EdgeInsets.zero,
                                                onTap: isOpening
                                                    ? null
                                                    : () =>
                                                          _openPublishedCourse(
                                                            c,
                                                          ),
                                                leading: CircleAvatar(
                                                  backgroundColor: primary
                                                      .withValues(alpha: 0.14),
                                                  child: Icon(
                                                    Icons.menu_book_rounded,
                                                    color: primary,
                                                  ),
                                                ),
                                                title: Text(
                                                  c.titre,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  '${c.matiereNom} • ${c.schoolLevel} • ${c.downloadsCount} téléch.',
                                                ),
                                                trailing: isOpening
                                                    ? const SizedBox(
                                                        width: 20,
                                                        height: 20,
                                                        child:
                                                            CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                      )
                                                    : Icon(
                                                        Icons
                                                            .chevron_right_rounded,
                                                        color: isDark
                                                            ? Colors.white60
                                                            : Colors.black54,
                                                      ),
                                              );
                                            },
                                          )
                                          .toList(),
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

  Widget _buildHeaderCard(
    BuildContext context,
    PublicProfile p,
    bool isDark,
    Color primary,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E26) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 42,
            backgroundColor: primary.withValues(alpha: 0.18),
            backgroundImage:
                (p.avatarUrl != null && p.avatarUrl!.isNotEmpty)
                    ? NetworkImage(p.avatarUrl!)
                    : null,
            child: (p.avatarUrl == null || p.avatarUrl!.isEmpty)
                ? Text(
                    p.username.characters.first.toUpperCase(),
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: primary,
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  p.username,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (p.isVerified) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.verified_rounded,
                  size: 20,
                  color: Color(0xFF3498DB),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _roleLabel(p),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: p.role == 'teacher'
                  ? const Color(0xFF9B59B6)
                  : p.role == 'admin'
                  ? const Color(0xFFE67E22)
                  : primary,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _statItem('Abonnés', p.followersCount),
              const SizedBox(width: 28),
              _statItem('Abonnements', p.followingCount),
            ],
          ),
          const SizedBox(height: 16),
          if (_isOwnProfile)
            OutlinedButton.icon(
              onPressed: () async {
                final updated = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const EditProfilePage()),
                );
                if (updated == true) _loadData();
              },
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('Modifier mon profil'),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DirectChatPage(otherUser: p),
                    ),
                  ).then((_) => _loadData()),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: const Text('Écrire'),
                ),
                FilledButton.icon(
                  onPressed: _followLoading ? null : _toggleFollow,
                  icon: Icon(
                    _isFollowing
                        ? Icons.check_rounded
                        : Icons.rss_feed_rounded,
                    size: 18,
                  ),
                  label: Text(_isFollowing ? 'Suivi' : 'Suivre'),
                ),
                OutlinedButton.icon(
                  onPressed: _friendLoading ? null : _handleFriendAction,
                  icon: Icon(
                    switch (_friendStatus) {
                      FriendshipStatus.accepted => Icons.how_to_reg_rounded,
                      FriendshipStatus.pendingSent =>
                        Icons.hourglass_top_rounded,
                      FriendshipStatus.pendingReceived =>
                        Icons.person_add_alt_1_rounded,
                      FriendshipStatus.none => Icons.person_add_outlined,
                    },
                    size: 18,
                  ),
                  label: Text(
                    switch (_friendStatus) {
                      FriendshipStatus.accepted => 'Ami(e)',
                      FriendshipStatus.pendingSent => 'Demande envoyée',
                      FriendshipStatus.pendingReceived => 'Accepter l\'ami',
                      FriendshipStatus.none => 'Ajouter en ami',
                    },
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _statItem(String label, int value) {
    return Column(
      children: [
        Text(
          '$value',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildSectionCard({
    required bool isDark,
    required String title,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E26) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
