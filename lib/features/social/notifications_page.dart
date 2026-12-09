import 'package:material_ui/material_ui.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/ngenou_ui.dart';
import 'friends_page.dart';
import 'public_profile_page.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool _loading = true;
  bool _offlineWarning = false;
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
        _items = cached;
        _loading = false;
      });
    } else {
      setState(() => _loading = true);
    }

    try {
      final list = await SocialNotificationsService.fetchNotifications();
      if (mounted) {
        setState(() {
          _items = list;
          _loading = false;
          _offlineWarning = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _offlineWarning = true;
        });
      }
    }
  }

  Future<void> _markAllRead() async {
    await SocialNotificationsService.markAllAsRead();
    await _load();
  }

  IconData _iconFor(String type) {
    return switch (type) {
      'friend_request' => Icons.person_add_alt_1_rounded,
      'friend_accepted' => Icons.how_to_reg_rounded,
      'post_comment' => Icons.chat_bubble_rounded,
      'post_reaction' => Icons.lightbulb_rounded,
      'teacher_approved' => Icons.verified_rounded,
      _ => Icons.notifications_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;

    return Scaffold(
      backgroundColor: ngenouBgColor(
        Theme.of(context).brightness == Brightness.dark,
      ),
      appBar: AppBar(
        title: const Text(
          'Notifications',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          if (_items.any((n) => !n.isRead))
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Tout lire'),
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
                  TextButton(
                    onPressed: _load,
                    child: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? const NgenouEmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'Aucune notification',
                        subtitle:
                            'Vous serez alerté ici lors de demandes d\'amitié, commentaires ou réactions.',
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: _items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final n = _items[idx];
                            return NgenouCard(
                              highlightColor: n.isRead ? null : primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              onTap: () async {
                                if (!n.isRead) {
                                  await SocialNotificationsService.markAsRead(
                                    n.id,
                                  );
                                }
                                if (!context.mounted) return;
                                if (n.type == 'friend_request' ||
                                    n.type == 'friend_accepted') {
                                  if (n.actorId != null) {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PublicProfilePage(
                                          userId: n.actorId!,
                                        ),
                                      ),
                                    );
                                  } else {
                                    await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const FriendsPage(),
                                      ),
                                    );
                                  }
                                }
                                _load();
                              },
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    backgroundColor: primary.withValues(
                                      alpha: 0.14,
                                    ),
                                    child: Icon(_iconFor(n.type), color: primary),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          n.title,
                                          style: TextStyle(
                                            fontWeight: n.isRead
                                                ? FontWeight.w600
                                                : FontWeight.w800,
                                          ),
                                        ),
                                        if (n.body.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            n.body,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              color: Colors.grey,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (!n.isRead)
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
