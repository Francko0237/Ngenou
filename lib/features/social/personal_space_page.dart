import 'package:material_ui/material_ui.dart';
import '../../core/models/social_post.dart';
import '../../core/models/teacher_course_item.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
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
    final content = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: NgenouPillTabs(
            labels: [
              'Publications (${_myPosts.length})',
              'Enregistrés (${_savedPosts.length})',
              'Créations (${_myCourses.length})',
            ],
            selectedIndex: _tabIndex,
            onChanged: (idx) {
              setState(() => _tabIndex = idx);
              _tabController.animateTo(idx);
            },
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
                      emptyText:
                          'Tu n\'as encore rien publié. Partage une découverte ou une question !',
                    ),
                    _buildPostList(
                      _savedPosts,
                      emptyText:
                          'Aucune publication enregistrée. Les éléments enregistrés restent lisibles hors-ligne.',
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
            left: 16,
            bottom: 16,
            child: FloatingActionButton.extended(
              heroTag: 'personal_post_embedded_fab',
              onPressed: _openComposer,
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Publier'),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: ngenouBgColor(
        Theme.of(context).brightness == Brightness.dark,
      ),
      appBar: AppBar(
        title: const Text(
          'Mon Jardin & Contenus',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openComposer,
        icon: const Icon(Icons.edit_rounded),
        label: const Text('Publier'),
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
            NgenouEmptyState(
              icon: Icons.bookmarks_outlined,
              title: 'Rien ici pour l\'instant',
              subtitle: emptyText,
              actionLabel: 'Publier',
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
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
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
    final isTeacher = _role == 'teacher' || _role == 'admin';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (isTeacher)
              Card(
                child: ListTile(
                  leading: const Icon(
                    Icons.co_present_rounded,
                    color: Color(0xFF9B59B6),
                  ),
                  title: const Text('Espace Enseignant'),
                  subtitle: const Text(
                    'Gérer mes cours publiés et annoncer de nouveaux contenus',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const EnseignantDashboardPage(),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (_myCourses.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Tes cours publiés et créations apparaîtront ici.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ..._myCourses.map(
                (c) => Card(
                  child: ListTile(
                    title: Text(
                      c.titre,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text('${c.matiereNom} • ${c.schoolLevel}'),
                    trailing: TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PostComposerPage(
                            initialType: PostType.discovery,
                            initialTitle: 'Nouveau cours : ${c.titre}',
                            initialBody: c.description.isNotEmpty
                                ? c.description
                                : 'Je viens de publier le cours « ${c.titre} » dans le catalogue NGENOU !',
                            linkedCourseId: c.id,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.campaign_rounded, size: 18),
                      label: const Text('Annoncer'),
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
