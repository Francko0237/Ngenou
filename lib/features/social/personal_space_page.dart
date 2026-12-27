import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_post.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../enseignant/enseignant_dashboard_page.dart';
import 'post_composer_page.dart';
import 'widgets/social_post_card.dart';

class PersonalSpacePage extends StatefulWidget {
  final bool embedded;
  const PersonalSpacePage({super.key, this.embedded = false});

  @override
  State<PersonalSpacePage> createState() => _PersonalSpacePageState();
}

class _PersonalSpacePageState extends State<PersonalSpacePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _tabIndex = 0;
  bool _loading = true;
  String _role = 'student';
  List<SocialPost> _myPosts = [];
  List<SocialPost> _savedPosts = [];
  List<TeacherCourseItem> _myCourses = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() => _tabIndex = _tabController.index);
      }
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    final uid = AuthService.currentUser?.id;
    final role = await AuthService.getUserRole();
    final results = await Future.wait([
      uid == null
          ? Future.value(<SocialPost>[])
          : SocialPostsService.fetchPostsByAuthor(uid),
      SocialPostsService.fetchSavedPosts(),
      (uid != null && (role == 'teacher' || role == 'admin'))
          ? SocialProfileService.fetchPublishedCoursesByTeacher(uid)
          : Future.value(<TeacherCourseItem>[]),
    ]);

    if (mounted) {
      setState(() {
        _role = role;
        _myPosts = results[0] as List<SocialPost>;
        _savedPosts = results[1] as List<SocialPost>;
        _myCourses = results[2] as List<TeacherCourseItem>;
        _loading = false;
      });
    }
  }

  Future<void> _openComposer() async {
    final created = await Navigator.push<SocialPost>(
      context,
      MaterialPageRoute(builder: (_) => const PostComposerPage()),
    );
    if (created != null && mounted) {
      setState(() => _myPosts.insert(0, created));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    final content = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Center(
            child: AppTabBar(
              labels: [
                context.t('social_chat.tab_posts_count', {
                  'count': '${_myPosts.length}',
                }),
                context.t('social_chat.tab_saved_count', {
                  'count': '${_savedPosts.length}',
                }),
                context.t('social_chat.tab_creations_count', {
                  'count': '${_myCourses.length}',
                }),
              ],
              selectedIndex: _tabIndex,
              onChanged: (idx) {
                setState(() => _tabIndex = idx);
                _tabController.animateTo(idx);
              },
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildPostList(
                      _myPosts,
                      emptyText: context.t('social_chat.my_posts_empty'),
                    ),
                    _buildPostList(
                      _savedPosts,
                      emptyText: context.t('social_chat.saved_posts_empty'),
                    ),
                    _buildCreationsTab(),
                  ],
                ),
        ),
      ],
    );

    if (widget.embedded) {
      return Stack(
        children: [
          content,
          Positioned(
            left: AppSpacing.md,
            bottom: AppSpacing.md,
            child: FloatingActionButton.extended(
              heroTag: 'personal_post_embedded_fab',
              onPressed: _openComposer,
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
              icon: const Icon(Icons.edit_rounded),
              label: Text(context.t('common.publish')),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          context.t('social_chat.personal_space_title'),
          style: context.text.titleLarge?.copyWith(fontSize: 19),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openComposer,
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        icon: const Icon(Icons.edit_rounded),
        label: Text(context.t('common.publish')),
      ),
      body: content,
    );
  }

  Widget _buildPostList(List<SocialPost> items, {required String emptyText}) {
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          children: [
            const SizedBox(height: 36),
            AppEmptyState(
              icon: Icons.bookmarks_outlined,
              title: context.t('social_chat.empty_here_title'),
              subtitle: emptyText,
              actionLabel: context.t('common.publish'),
              onAction: _openComposer,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth + 40,
          ),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
              90,
            ),
            itemCount: items.length,
            separatorBuilder: (_, __) =>
                const SizedBox(height: AppSpacing.sm + 4),
            itemBuilder: (_, idx) {
              final post = items[idx];
              return SocialPostCard(
                post: post,
                onPostRemoved: _loadAll,
                onAuthorBlocked: (_) => _loadAll(),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildCreationsTab() {
    final c = context.colors;
    final isTeacher = _role == 'teacher' || _role == 'admin';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.feedMaxWidth + 40,
        ),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            if (isTeacher)
              Card(
                child: ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF9B59B6).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                    ),
                    child: const Icon(
                      Icons.co_present_rounded,
                      color: Color(0xFF9B59B6),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    context.t('social_chat.teacher_space_title'),
                    style: context.text.titleSmall,
                  ),
                  subtitle: Text(
                    context.t('social_chat.teacher_space_sub'),
                    style: context.text.bodySmall,
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: c.textSecondary,
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const EnseignantDashboardPage(),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.sm + 4),
            if (_myCourses.isEmpty)
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Text(
                  context.t('social_chat.creations_empty'),
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium,
                ),
              )
            else
              ..._myCourses.map(
                (course) => Card(
                  child: ListTile(
                    title: Text(
                      course.titre,
                      style: context.text.titleSmall?.copyWith(fontSize: 14),
                    ),
                    subtitle: Text(
                      '${course.matiereNom} • ${course.schoolLevel}',
                      style: context.text.bodySmall,
                    ),
                    trailing: TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PostComposerPage(
                            initialType: PostType.discovery,
                            initialTitle: context.tRead(
                              'social_chat.announce_course_title',
                              {'title': course.titre},
                            ),
                            initialBody: course.description.isNotEmpty
                                ? course.description
                                : context.tRead(
                                    'social_chat.announce_course_body',
                                    {'title': course.titre},
                                  ),
                            linkedCourseId: course.id,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.campaign_rounded, size: 18),
                      label: Text(context.t('social_chat.announce_btn')),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
