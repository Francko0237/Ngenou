import 'package:material_ui/material_ui.dart';
import '../../core/services/social_notifications_service.dart';
import 'friends_page.dart';
import 'public_profile_page.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool _loading = true;
  List<SocialNotificationItem> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await SocialNotificationsService.fetchNotifications();
    if (mounted) {
      setState(() {
        _items = list;
        _loading = false;
      });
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
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (_items.any((n) => !n.isRead))
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Tout lire'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const Center(child: Text('Aucune notification pour le moment.'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final n = _items[idx];
                      return Card(
                        color: n.isRead
                            ? null
                            : primary.withValues(alpha: 0.08),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: primary.withValues(alpha: 0.14),
                            child: Icon(_iconFor(n.type), color: primary),
                          ),
                          title: Text(
                            n.title,
                            style: TextStyle(
                              fontWeight:
                                  n.isRead ? FontWeight.w600 : FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(n.body),
                          trailing: n.isRead
                              ? null
                              : Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                          onTap: () async {
                            if (!n.isRead) {
                              await SocialNotificationsService.markAsRead(n.id);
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
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
