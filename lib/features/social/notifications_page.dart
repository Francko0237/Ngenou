import 'package:material_ui/material_ui.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
import 'friends_page.dart';
import 'post_detail_page.dart';
import 'public_profile_page.dart';

enum _NotifFilter {
  all('Toutes'),
  unread('Non lues'),
  interactions('Commentaires & Likes'),
  friends('Amis');

  final String label;
  const _NotifFilter(this.label);
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool _loading = true;
  bool _offlineWarning = false;
  _NotifFilter _filter = _NotifFilter.all;
  List<SocialNotificationItem> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cached = await SocialNotificationsService.getCachedNotifications();
    if (cached.isNotEmpty && mounted) {
      setState(() {
        _items = _dedupeReactions(cached);
        _loading = false;
      });
    } else {
      setState(() => _loading = true);
    }

    try {
      final list = await SocialNotificationsService.fetchNotifications();
      if (mounted) {
        setState(() {
          _items = _dedupeReactions(list);
          _loading = false;
          _offlineWarning = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _items = _dedupeReactions(_items);
          _loading = false;
          _offlineWarning = true;
        });
      }
    }
  }

  /// Affiche une seule notification « Publication jugée utile » par publication.
  List<SocialNotificationItem> _dedupeReactions(
    List<SocialNotificationItem> list,
  ) {
    final seenReactionTargets = <String>{};
    final result = <SocialNotificationItem>[];
    for (final n in list) {
      if (n.type == 'post_reaction' &&
          n.targetId != null &&
          n.targetId!.isNotEmpty) {
        if (seenReactionTargets.contains(n.targetId)) continue;
        seenReactionTargets.add(n.targetId!);
      }
      result.add(n);
    }
    return result;
  }

  Future<void> _markAllRead() async {
    await SocialNotificationsService.markAllAsRead();
    await _load();
  }

  List<SocialNotificationItem> get _filteredItems {
    return switch (_filter) {
      _NotifFilter.all => _items,
      _NotifFilter.unread => _items.where((n) => !n.isRead).toList(),
      _NotifFilter.interactions =>
        _items
            .where((n) => n.type == 'post_comment' || n.type == 'post_reaction')
            .toList(),
      _NotifFilter.friends =>
        _items
            .where(
              (n) =>
                  n.type == 'friend_request' ||
                  n.type == 'friend_accepted' ||
                  n.type == 'direct_message',
            )
            .toList(),
    };
  }

  (IconData, Color, String) _styleFor(String type) {
    return switch (type) {
      'friend_request' => (
        Icons.person_add_alt_1_rounded,
        const Color(0xFF6366F1),
        'Invitation',
      ),
      'friend_accepted' => (
        Icons.how_to_reg_rounded,
        const Color(0xFF2ECC71),
        'Amitié',
      ),
      'post_comment' => (
        Icons.chat_bubble_rounded,
        const Color(0xFF1877F2),
        'Commentaire',
      ),
      'post_reaction' => (
        Icons.lightbulb_rounded,
        const Color(0xFFF59E0B),
        'Réaction',
      ),
      'teacher_approved' => (
        Icons.verified_rounded,
        const Color(0xFF0EA5E9),
        'Certification',
      ),
      'direct_message' => (
        Icons.mark_chat_unread_rounded,
        const Color(0xFF14B8A6),
        'Message',
      ),
      _ => (Icons.notifications_rounded, const Color(0xFF64748B), 'Alerte'),
    };
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'À l\'instant';
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    if (diff.inDays == 1) return 'Hier';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} j';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  Future<void> _onNotificationTap(SocialNotificationItem n) async {
    if (!n.isRead) {
      await SocialNotificationsService.markAsRead(n.id);
    }
    if (!mounted) return;

    if (n.type == 'post_comment' || n.type == 'post_reaction') {
      if (n.targetId == null || n.targetId!.isEmpty) {
        _load();
        return;
      }

      // Afficher un léger indicateur pendant le chargement du post cible
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      final post = await SocialPostsService.fetchPostById(n.targetId!);
      if (!mounted) return;
      Navigator.pop(context); // Ferme le loader

      if (post == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Cette publication est introuvable ou a été supprimée.',
            ),
          ),
        );
        _load();
        return;
      }

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PostDetailPage(
            post: post,
            openCommentsOnLoad: n.type == 'post_comment',
          ),
        ),
      );
      _load();
      return;
    }

    if (n.type == 'friend_request' ||
        n.type == 'friend_accepted' ||
        n.type == 'direct_message') {
      if (n.actorId != null && n.actorId!.isNotEmpty) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PublicProfilePage(userId: n.actorId!),
          ),
        );
      } else {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const FriendsPage()),
        );
      }
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final filtered = _filteredItems;
    final unreadCount = _items.where((n) => !n.isRead).length;

    // Groupement temporel : Aujourd'hui / Cette semaine / Plus ancien
    final now = DateTime.now();
    final today = <SocialNotificationItem>[];
    final thisWeek = <SocialNotificationItem>[];
    final older = <SocialNotificationItem>[];

    for (final n in filtered) {
      final diffDays = now.difference(n.createdAt).inDays;
      if (diffDays == 0 && n.createdAt.day == now.day) {
        today.add(n);
      } else if (diffDays < 7) {
        thisWeek.add(n);
      } else {
        older.add(n);
      }
    }

    return Scaffold(
      backgroundColor: ngenouBgColor(isDark),
      appBar: AppBar(
        title: Row(
          children: [
            const Text(
              'Notifications',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$unreadCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          if (unreadCount > 0)
            TextButton.icon(
              onPressed: _markAllRead,
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: const Text('Tout lire'),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_offlineWarning)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: Colors.orange.withValues(alpha: 0.14),
              child: Row(
                children: [
                  const Icon(
                    Icons.wifi_off_rounded,
                    size: 16,
                    color: Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Vérifiez votre connexion internet (notifications en cache).',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(onPressed: _load, child: const Text('Réessayer')),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: NgenouPillTabs(
              labels: _NotifFilter.values.map((f) => f.label).toList(),
              selectedIndex: _filter.index,
              scrollable: true,
              onChanged: (idx) =>
                  setState(() => _filter = _NotifFilter.values[idx]),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                ? const NgenouEmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'Aucune notification',
                    subtitle:
                        'Vous serez alerté ici lors de demandes d\'amitié, commentaires ou réactions.',
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      children: [
                        if (today.isNotEmpty) ...[
                          _sectionTitle('Aujourd\'hui', isDark),
                          ...today.map(
                            (n) => _buildNotificationCard(n, isDark, primary),
                          ),
                        ],
                        if (thisWeek.isNotEmpty) ...[
                          _sectionTitle('Cette semaine', isDark),
                          ...thisWeek.map(
                            (n) => _buildNotificationCard(n, isDark, primary),
                          ),
                        ],
                        if (older.isNotEmpty) ...[
                          _sectionTitle('Plus ancien', isDark),
                          ...older.map(
                            (n) => _buildNotificationCard(n, isDark, primary),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: isDark ? Colors.white54 : Colors.black54,
        ),
      ),
    );
  }

  Widget _buildNotificationCard(
    SocialNotificationItem n,
    bool isDark,
    Color primary,
  ) {
    final (icon, accent, tag) = _styleFor(n.type);
    final isActionable =
        n.type == 'post_comment' ||
        n.type == 'post_reaction' ||
        n.type == 'friend_request' ||
        n.type == 'friend_accepted' ||
        n.type == 'direct_message';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _onNotificationTap(n),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: n.isRead
                ? ngenouCardColor(isDark)
                : accent.withValues(alpha: isDark ? 0.14 : 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: n.isRead
                  ? ngenouBorderColor(isDark)
                  : accent.withValues(alpha: 0.38),
              width: n.isRead ? 1 : 1.3,
            ),
            boxShadow: isDark
                ? null
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _relativeTime(n.createdAt),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                        ),
                        if (!n.isRead) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      n.title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: n.isRead
                            ? FontWeight.w600
                            : FontWeight.w800,
                      ),
                    ),
                    if (n.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        n.body,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.35,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isActionable) ...[
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
