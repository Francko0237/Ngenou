import 'package:material_ui/material_ui.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/direct_messages_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
import 'direct_chat_page.dart';
import 'public_profile_page.dart';

class FriendsPage extends StatefulWidget {
  final bool embedded;
  const FriendsPage({super.key, this.embedded = false});

  @override
  State<FriendsPage> createState() => _FriendsPageState();
}

class _FriendsPageState extends State<FriendsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchCtrl = TextEditingController();
  int _tabIndex = 0;
  bool _loading = true;
  bool _searching = false;
  List<FriendshipEntry> _entries = [];
  List<PublicProfile> _searchResults = [];
  List<DirectConversationSummary> _conversations = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging && mounted) {
        setState(() => _tabIndex = _tabController.index);
      }
    });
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
      final results = await Future.wait([
        SocialFriendsService.fetchMyFriendships(),
        SocialFriendsService.searchUsers(''),
        DirectMessagesService.fetchConversations().catchError(
          (_) => <DirectConversationSummary>[],
        ),
      ]);
      if (mounted) {
        setState(() {
          _entries = results[0] as List<FriendshipEntry>;
          _searchResults = results[1] as List<PublicProfile>;
          _conversations = results[2] as List<DirectConversationSummary>;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runSearch(String q) async {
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

  void _openChat(PublicProfile user) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DirectChatPage(otherUser: user)),
    ).then((_) => _load());
  }

  void _openProfile(PublicProfile user) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PublicProfilePage(userId: user.id, initialName: user.username),
      ),
    ).then((_) => _load());
  }

  FriendshipStatus _statusForUser(String userId) {
    for (final e in _entries) {
      if (e.otherUser.id == userId) {
        if (e.status == 'accepted') return FriendshipStatus.accepted;
        if (e.status == 'pending') {
          return e.isIncoming
              ? FriendshipStatus.pendingReceived
              : FriendshipStatus.pendingSent;
        }
      }
    }
    return FriendshipStatus.none;
  }

  Widget _friendshipBadge(FriendshipStatus status) {
    final (label, color) = switch (status) {
      FriendshipStatus.accepted => ('Amis', const Color(0xFF2ECC71)),
      FriendshipStatus.pendingSent => (
        'Invitation envoyée',
        const Color(0xFFF59E0B),
      ),
      FriendshipStatus.pendingReceived => (
        'Invitation reçue',
        const Color(0xFF3498DB),
      ),
      FriendshipStatus.none => ('Non amis', Colors.grey),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final friends = _entries.where((e) => e.status == 'accepted').toList();
    final requests = _entries.where((e) => e.status == 'pending').toList();
    final unreadTotal = _conversations.fold<int>(
      0,
      (sum, c) => sum + c.unreadCount,
    );

    final content = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: NgenouPillTabs(
            labels: [
              unreadTotal > 0 ? 'Messages ($unreadTotal)' : 'Messages',
              'Amis (${friends.length})',
              'Demandes (${requests.length})',
              'Rechercher',
            ],
            selectedIndex: _tabIndex,
            scrollable: true,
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
                    _buildMessagesTab(),
                    _buildFriendsList(friends),
                    _buildRequestsList(requests),
                    _buildSearchTab(),
                  ],
                ),
        ),
      ],
    );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: ngenouBgColor(
        Theme.of(context).brightness == Brightness.dark,
      ),
      appBar: AppBar(
        title: const Text(
          'Amis & Messages',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: content,
    );
  }

  Widget _buildMessagesTab() {
    if (_conversations.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 36),
            NgenouEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'Aucune conversation',
              subtitle:
                  'Écris à un ami ou à n\'importe quel apprenant depuis l\'onglet Rechercher.',
              actionLabel: 'Rechercher',
              onAction: () {
                setState(() => _tabIndex = 3);
                _tabController.animateTo(3);
              },
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _conversations.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, idx) {
          final c = _conversations[idx];
          final u = c.otherUser;
          return NgenouCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            onTap: () => _openChat(u),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundImage:
                      (u.avatarUrl != null && u.avatarUrl!.isNotEmpty)
                      ? NetworkImage(u.avatarUrl!)
                      : null,
                  child: (u.avatarUrl == null || u.avatarUrl!.isEmpty)
                      ? Text(u.username.characters.first.toUpperCase())
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              u.username,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _friendshipBadge(c.friendshipStatus),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        c.lastMessage.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: c.unreadCount > 0
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: c.unreadCount > 0 ? null : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                Builder(
                  builder: (context) {
                    final myUid = AuthService.currentUser?.id;
                    final m = c.lastMessage;
                    final local = m.createdAt.toLocal();
                    final timeStr =
                        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

                    if (c.unreadCount > 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            timeStr,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Theme.of(context).primaryColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).primaryColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${c.unreadCount}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    final isMine = m.senderId == myUid;
                    final (statusIcon, statusText, statusColor) = isMine
                        ? (m.isRead
                              ? (
                                  Icons.done_all_rounded,
                                  'Lu',
                                  const Color(0xFF38BDF8),
                                )
                              : (m.isDelivered
                                    ? (
                                        Icons.done_all_rounded,
                                        'Reçu',
                                        Colors.grey,
                                      )
                                    : (
                                        Icons.done_rounded,
                                        'Envoyé',
                                        Colors.grey,
                                      )))
                        : (
                            Icons.done_all_rounded,
                            'Lu',
                            const Color(0xFF38BDF8),
                          );

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          timeStr,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(statusIcon, size: 15, color: statusColor),
                            const SizedBox(width: 3),
                            Text(
                              statusText,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFriendsList(List<FriendshipEntry> friends) {
    if (friends.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 36),
            NgenouEmptyState(
              icon: Icons.people_outline_rounded,
              title: 'Aucun ami pour le moment',
              subtitle:
                  'Recherche tes camarades de classe ou collègues pour partager et discuter.',
              actionLabel: 'Rechercher',
              onAction: () {
                setState(() => _tabIndex = 3);
                _tabController.animateTo(3);
              },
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
          return NgenouCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            onTap: () => _openProfile(e.otherUser),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundImage:
                      (e.otherUser.avatarUrl != null &&
                          e.otherUser.avatarUrl!.isNotEmpty)
                      ? NetworkImage(e.otherUser.avatarUrl!)
                      : null,
                  child:
                      (e.otherUser.avatarUrl == null ||
                          e.otherUser.avatarUrl!.isEmpty)
                      ? Text(e.otherUser.username.characters.first.toUpperCase())
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              e.otherUser.username,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _friendshipBadge(FriendshipStatus.accepted),
                        ],
                      ),
                      Text(
                        e.otherUser.bio?.isNotEmpty == true
                            ? e.otherUser.bio!
                            : 'Apprenant NGENOU',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Écrire un message',
                  icon: Icon(
                    Icons.chat_bubble_outline_rounded,
                    color: Theme.of(context).primaryColor,
                  ),
                  onPressed: () => _openChat(e.otherUser),
                ),
                IconButton(
                  tooltip: 'Retirer des amis',
                  icon: const Icon(Icons.person_remove_outlined),
                  onPressed: () async {
                    await SocialFriendsService.removeFriendship(e.friendshipId);
                    _load();
                  },
                ),
              ],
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
            SizedBox(height: 36),
            NgenouEmptyState(
              icon: Icons.mark_email_read_outlined,
              title: 'Aucune demande en attente',
              subtitle:
                  'Les demandes d\'amitié reçues et envoyées s\'afficheront ici.',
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
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Écrire',
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    onPressed: () => _openChat(e.otherUser),
                  ),
                  if (e.isIncoming) ...[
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
                  ] else
                    TextButton(
                      onPressed: () async {
                        await SocialFriendsService.removeFriendship(
                          e.friendshipId,
                        );
                        _load();
                      },
                      child: const Text('Annuler'),
                    ),
                ],
              ),
              onTap: () => _openProfile(e.otherUser),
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
            decoration: ngenouInputDecoration(
              context,
              hintText: 'Rechercher un nom d\'utilisateur...',
              prefixIcon: Icons.search_rounded,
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
              ? const NgenouEmptyState(
                  icon: Icons.person_search_rounded,
                  title: 'Trouver des camarades',
                  subtitle:
                      'Saisis un nom d\'utilisateur ci-dessus pour découvrir des profils.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _searchResults.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final p = _searchResults[idx];
                    final fStatus = _statusForUser(p.id);
                    return NgenouCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      onTap: () => _openProfile(p),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundImage:
                                (p.avatarUrl != null && p.avatarUrl!.isNotEmpty)
                                ? NetworkImage(p.avatarUrl!)
                                : null,
                            child: (p.avatarUrl == null || p.avatarUrl!.isEmpty)
                                ? Text(
                                    p.username.characters.first.toUpperCase(),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        p.username,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (p.isVerified) ...[
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 14,
                                        color: Color(0xFF3498DB),
                                      ),
                                    ],
                                    const SizedBox(width: 6),
                                    _friendshipBadge(fStatus),
                                  ],
                                ),
                                Text(
                                  p.role == 'teacher'
                                      ? 'Enseignant vérifié'
                                      : 'Apprenant',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: fStatus == FriendshipStatus.accepted
                                ? 'Écrire à votre ami(e)'
                                : 'Écrire (envoie une invitation)',
                            icon: Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: Theme.of(context).primaryColor,
                            ),
                            onPressed: () => _openChat(p),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
