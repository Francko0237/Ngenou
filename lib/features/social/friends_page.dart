import 'package:material_ui/material_ui.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import 'public_profile_page.dart';

class FriendsPage extends StatefulWidget {
  const FriendsPage({super.key});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  bool _searching = false;
  List<FriendshipEntry> _entries = [];
  List<PublicProfile> _searchResults = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await SocialFriendsService.fetchMyFriendships();
      if (mounted) {
        setState(() {
          _entries = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runSearch(String q) async {
    if (q.trim().isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() => _searching = true);
    try {
      final res = await SocialFriendsService.searchUsers(q);
      if (mounted) {
        setState(() {
          _searchResults = res;
          _searching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final friends = _entries.where((e) => e.status == 'accepted').toList();
    final requests = _entries.where((e) => e.status == 'pending').toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Amis & Camarades'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Amis (${friends.length})'),
            Tab(text: 'Demandes (${requests.length})'),
            const Tab(text: 'Rechercher'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildFriendsList(friends),
                _buildRequestsList(requests),
                _buildSearchTab(),
              ],
            ),
    );
  }

  Widget _buildFriendsList(List<FriendshipEntry> friends) {
    if (friends.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'Tu n\'as pas encore d\'amis ajoutés. Utilise l\'onglet Rechercher pour trouver des camarades.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: friends.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, idx) {
          final e = friends[idx];
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundImage: (e.otherUser.avatarUrl != null &&
                        e.otherUser.avatarUrl!.isNotEmpty)
                    ? NetworkImage(e.otherUser.avatarUrl!)
                    : null,
                child: (e.otherUser.avatarUrl == null ||
                        e.otherUser.avatarUrl!.isEmpty)
                    ? Text(e.otherUser.username.characters.first.toUpperCase())
                    : null,
              ),
              title: Text(
                e.otherUser.username,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                e.otherUser.bio?.isNotEmpty == true
                    ? e.otherUser.bio!
                    : 'Apprenant NGENOU',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: 'Retirer des amis',
                icon: const Icon(Icons.person_remove_outlined),
                onPressed: () async {
                  await SocialFriendsService.removeFriendship(e.friendshipId);
                  _load();
                },
              ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PublicProfilePage(
                    userId: e.otherUser.id,
                    initialName: e.otherUser.username,
                  ),
                ),
              ).then((_) => _load()),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequestsList(List<FriendshipEntry> requests) {
    if (requests.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Aucune demande en attente.')),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: requests.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, idx) {
          final e = requests[idx];
          return Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Text(
                  e.otherUser.username.characters.first.toUpperCase(),
                ),
              ),
              title: Text(
                e.otherUser.username,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                e.isIncoming ? 'Demande reçue' : 'Demande envoyée',
              ),
              trailing: e.isIncoming
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Refuser',
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.redAccent,
                          ),
                          onPressed: () async {
                            await SocialFriendsService.declineRequest(
                              e.friendshipId,
                            );
                            _load();
                          },
                        ),
                        IconButton(
                          tooltip: 'Accepter',
                          icon: const Icon(
                            Icons.check_rounded,
                            color: Color(0xFF2ECC71),
                          ),
                          onPressed: () async {
                            await SocialFriendsService.acceptRequest(
                              e.friendshipId,
                            );
                            _load();
                          },
                        ),
                      ],
                    )
                  : TextButton(
                      onPressed: () async {
                        await SocialFriendsService.removeFriendship(
                          e.friendshipId,
                        );
                        _load();
                      },
                      child: const Text('Annuler'),
                    ),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PublicProfilePage(
                    userId: e.otherUser.id,
                    initialName: e.otherUser.username,
                  ),
                ),
              ).then((_) => _load()),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSearchTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Rechercher un nom d\'utilisateur...',
              prefixIcon: const Icon(Icons.search_rounded),
              border: const OutlineInputBorder(),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
                        _runSearch('');
                      },
                    )
                  : null,
            ),
            onChanged: _runSearch,
          ),
        ),
        Expanded(
          child: _searching
              ? const Center(child: CircularProgressIndicator())
              : _searchResults.isEmpty
                  ? const Center(
                      child: Text(
                        'Saisis un nom pour trouver des membres.',
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _searchResults.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final p = _searchResults[idx];
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              child: Text(
                                p.username.characters.first.toUpperCase(),
                              ),
                            ),
                            title: Text(
                              p.username,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              p.role == 'teacher'
                                  ? 'Enseignant vérifié'
                                  : 'Apprenant',
                            ),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PublicProfilePage(
                                  userId: p.id,
                                  initialName: p.username,
                                ),
                              ),
                            ).then((_) => _load()),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
