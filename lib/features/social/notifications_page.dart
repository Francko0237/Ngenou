import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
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

  (IconData, AppSemanticTone, String) _styleFor(String type) {
    return switch (type) {
      'friend_request' => (
        Icons.person_add_alt_1_rounded,
        AppSemanticTone.info,
        'Invitation',
      ),
      'friend_accepted' => (
        Icons.how_to_reg_rounded,
        AppSemanticTone.success,
        'Amitié',
      ),
      'post_comment' => (
        Icons.chat_bubble_rounded,
        AppSemanticTone.primary,
        'Commentaire',
      ),
      'post_reaction' => (
        Icons.lightbulb_rounded,
        AppSemanticTone.question,
        'Réaction',
      ),
      'teacher_approved' => (
        Icons.verified_rounded,
        AppSemanticTone.info,
        'Certification',
      ),
      'direct_message' => (
        Icons.mark_chat_unread_rounded,
        AppSemanticTone.success,
        'Message',
      ),
      _ => (Icons.notifications_rounded, AppSemanticTone.primary, 'Alerte'),
    };
  }

  Color _accentForTone(AppSemanticTone tone, AppColorTokens c) =>
      switch (tone) {
        AppSemanticTone.primary => c.primary,
        AppSemanticTone.success => c.success,
        AppSemanticTone.warning => c.warning,
        AppSemanticTone.error => c.error,
        AppSemanticTone.info => c.info,
        AppSemanticTone.question => c.questionBadge,
      };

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
    if (!n.isRead) await SocialNotificationsService.markAsRead(n.id);
    if (!mounted) return;

    if (n.type == 'post_comment' || n.type == 'post_reaction') {
      if (n.targetId == null || n.targetId!.isEmpty) {
        _load();
        return;
      }
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );
      final post = await SocialPostsService.fetchPostById(n.targetId!);
      if (!mounted) return;
      Navigator.pop(context);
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
    final c = context.colors;
    final filtered = _filteredItems;
    final unreadCount = _items.where((n) => !n.isRead).length;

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
      backgroundColor: c.background,
      appBar: AppBar(
        title: Row(
          children: [
            Text(
              'Notifications',
              style: context.text.titleLarge?.copyWith(fontSize: 19),
            ),
            if (unreadCount > 0) ...[
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: c.primary,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '$unreadCount',
                  style: context.text.labelSmall?.copyWith(color: c.onPrimary),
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
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              color: c.warning.withValues(alpha: 0.14),
              child: Row(
                children: [
                  Icon(Icons.wifi_off_rounded, size: 16, color: c.warning),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Vérifiez votre connexion internet (notifications en cache).',
                      style: context.text.bodySmall,
                    ),
                  ),
                  TextButton(onPressed: _load, child: const Text('Réessayer')),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: AppTabBar(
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
                ? const AppEmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: 'Aucune notification',
                    subtitle:
                        'Vous serez alerté ici lors de demandes d\'amitié, commentaires ou réactions.',
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.xs + 2,
                        AppSpacing.md,
                        AppSpacing.xl,
                      ),
                      children: [
                        if (today.isNotEmpty) ...[
                          _sectionLabel('Aujourd\'hui'),
                          ...today.map(_buildNotifCard),
                        ],
                        if (thisWeek.isNotEmpty) ...[
                          _sectionLabel('Cette semaine'),
                          ...thisWeek.map(_buildNotifCard),
                        ],
                        if (older.isNotEmpty) ...[
                          _sectionLabel('Plus ancien'),
                          ...older.map(_buildNotifCard),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        4,
        AppSpacing.sm + 2,
        4,
        AppSpacing.sm,
      ),
      child: Text(
        title.toUpperCase(),
        style: context.text.labelSmall?.copyWith(letterSpacing: 0.7),
      ),
    );
  }

  Widget _buildNotifCard(SocialNotificationItem n) {
    final c = context.colors;
    final (icon, tone, tag) = _styleFor(n.type);
    final accent = _accentForTone(tone, c);
    final isActionable =
        n.type == 'post_comment' ||
        n.type == 'post_reaction' ||
        n.type == 'friend_request' ||
        n.type == 'friend_accepted' ||
        n.type == 'direct_message';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: () => _onNotificationTap(n),
        child: AnimatedContainer(
          duration: AppDurations.normal,
          padding: const EdgeInsets.all(AppSpacing.cardPadding - 4),
          decoration: BoxDecoration(
            color: n.isRead
                ? c.cardSurface
                : accent.withValues(
                    alpha: Theme.of(context).brightness == Brightness.dark
                        ? 0.14
                        : 0.06,
                  ),
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: n.isRead ? c.border : accent.withValues(alpha: 0.38),
              width: n.isRead ? 1 : 1.3,
            ),
            boxShadow: Theme.of(context).brightness == Brightness.light
                ? AppShadows.cardLight()
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppRadius.chip + 1),
                ),
                child: Icon(icon, color: accent, size: 22),
              ),
              const SizedBox(width: AppSpacing.sm + 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppBadge(label: tag, tone: tone),
                        const Spacer(),
                        Text(
                          _relativeTime(n.createdAt),
                          style: context.text.bodySmall,
                        ),
                        if (!n.isRead) ...[
                          const SizedBox(width: AppSpacing.xs + 2),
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
                    const SizedBox(height: AppSpacing.xs + 2),
                    Text(
                      n.title,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: n.isRead
                            ? FontWeight.w600
                            : FontWeight.w800,
                      ),
                    ),
                    if (n.body.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(n.body, style: context.text.bodyMedium),
                    ],
                  ],
                ),
              ),
              if (isActionable) ...[
                const SizedBox(width: AppSpacing.xs + 2),
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm + 4),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: c.textDisabled,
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
