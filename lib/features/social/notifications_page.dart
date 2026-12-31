import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/app_flow_service.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/services/social_posts_service.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/user_avatar.dart';
import '../admin/admin_reports_page.dart';
import '../admin/subject_requests_admin_page.dart';
import '../course_builder/shared_courses_inbox_page.dart';
import 'friends_page.dart';
import 'post_detail_page.dart';
import 'public_profile_page.dart';

enum _NotifFilter {
  all('social_chat.notif_filter_all'),
  unread('social_chat.notif_filter_unread'),
  interactions('social_chat.notif_filter_interactions'),
  friends('community.friends');

  final String labelKey;
  const _NotifFilter(this.labelKey);
}

class NotificationsPage extends StatefulWidget {
  final bool embedded;

  const NotificationsPage({
    super.key,
    this.embedded = false,
  });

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

  Future<void> _load({bool forceRefresh = false}) async {
    final cached = await SocialNotificationsService.getCachedNotifications();
    if (cached.isNotEmpty && mounted) {
      setState(() {
        _items = _dedupeReactions(cached);
        _loading = false;
      });
    } else if (_items.isEmpty && mounted) {
      setState(() => _loading = true);
    }

    try {
      final list = await SocialNotificationsService.fetchNotifications(
        forceRefresh: forceRefresh,
      );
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
    if (mounted) {
      setState(() {
        _items = _items.map((n) => n.copyWith(isRead: true)).toList();
      });
    }
    await SocialNotificationsService.markAllAsRead();
    await _load(forceRefresh: true);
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

  (IconData, AppSemanticTone, String) _styleFor(
    BuildContext context,
    String type,
  ) {
    return switch (type) {
      'friend_request' => (
        Icons.person_add_alt_1_rounded,
        AppSemanticTone.info,
        context.t('social_chat.notif_type_invite'),
      ),
      'friend_accepted' => (
        Icons.how_to_reg_rounded,
        AppSemanticTone.success,
        context.t('social_chat.notif_type_friendship'),
      ),
      'post_comment' => (
        Icons.chat_bubble_rounded,
        AppSemanticTone.primary,
        context.t('social_chat.notif_type_comment'),
      ),
      'post_reaction' => (
        Icons.lightbulb_rounded,
        AppSemanticTone.question,
        context.t('social_chat.notif_type_reaction'),
      ),
      'teacher_approved' => (
        Icons.verified_rounded,
        AppSemanticTone.info,
        context.t('social_chat.notif_type_certification'),
      ),
      'teacher_request_pending' => (
        Icons.hourglass_top_rounded,
        AppSemanticTone.info,
        context.t('social_chat.notif_type_teacher_pending'),
      ),
      'teacher_rejected' => (
        Icons.cancel_outlined,
        AppSemanticTone.warning,
        context.t('social_chat.notif_type_certification'),
      ),
      'parent_linked' => (
        Icons.family_restroom_rounded,
        AppSemanticTone.success,
        context.t('social_chat.notif_type_parent'),
      ),
      'parent_unlinked' => (
        Icons.link_off_rounded,
        AppSemanticTone.warning,
        context.t('social_chat.notif_type_parent'),
      ),
      'course_shared' => (
        Icons.send_rounded,
        AppSemanticTone.primary,
        context.t('social_chat.notif_type_course_shared'),
      ),
      'subject_request' => (
        Icons.category_rounded,
        AppSemanticTone.info,
        context.t('social_chat.notif_type_subject_request'),
      ),
      'subject_request_approved' => (
        Icons.check_circle_rounded,
        AppSemanticTone.success,
        context.t('social_chat.notif_type_subject_request'),
      ),
      'subject_request_rejected' => (
        Icons.cancel_rounded,
        AppSemanticTone.warning,
        context.t('social_chat.notif_type_subject_request'),
      ),
      'direct_message' => (
        Icons.mark_chat_unread_rounded,
        AppSemanticTone.success,
        context.t('social_chat.notif_type_message'),
      ),
      'content_report' => (
        Icons.flag_rounded,
        AppSemanticTone.error,
        context.t('social_chat.notif_type_report'),
      ),
      'teacher_revoked' => (
        Icons.info_outline_rounded,
        AppSemanticTone.warning,
        context.t('social_chat.notif_type_role'),
      ),
      'app_update' || 'new_release' => (
        Icons.system_update_rounded,
        AppSemanticTone.primary,
        context.t('social_chat.notif_type_update'),
      ),
      _ => (
        Icons.notifications_rounded,
        AppSemanticTone.primary,
        context.t('social_chat.notif_type_alert'),
      ),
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
        AppSemanticTone.neutral => c.textSecondary,
      };

  String _relativeTime(BuildContext context, DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return context.t('social_chat.time_just_now');
    if (diff.inMinutes < 60) {
      return context.t('social_chat.time_minutes_ago', {
        'count': '${diff.inMinutes}',
      });
    }
    if (diff.inHours < 24) {
      return context.t('social_chat.time_hours_ago', {
        'count': '${diff.inHours}',
      });
    }
    if (diff.inDays == 1) return context.t('community.yesterday');
    if (diff.inDays < 7) {
      return context.t('social_chat.time_days_ago', {
        'count': '${diff.inDays}',
      });
    }
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  Future<void> _onNotificationTap(SocialNotificationItem n) async {
    if (!n.isRead) {
      final isGroupedReaction =
          n.type == 'post_reaction' &&
          n.targetId != null &&
          n.targetId!.isNotEmpty;
      if (mounted) {
        setState(() {
          _items = _items.map((item) {
            final match =
                item.id == n.id ||
                (isGroupedReaction &&
                    item.type == 'post_reaction' &&
                    item.targetId == n.targetId);
            return match ? item.copyWith(isRead: true) : item;
          }).toList();
        });
      }
      if (isGroupedReaction) {
        await SocialNotificationsService.markTargetAsRead(
          type: n.type,
          targetId: n.targetId!,
        );
      } else {
        await SocialNotificationsService.markAsRead(n.id);
      }
      // S'il ne reste plus aucune notification non lue affichée, on nettoie
      // aussi d'éventuelles lignes résiduelles plus anciennes côté serveur.
      if (_items.every((x) => x.isRead)) {
        unawaited(SocialNotificationsService.markAllAsRead());
      }
    }
    if (!mounted) return;

    if (n.type == 'post_comment' || n.type == 'post_reaction') {
      if (n.targetId == null || n.targetId!.isEmpty) {
        _load(forceRefresh: true);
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
          SnackBar(
            content: Text(context.tRead('social_chat.post_not_found')),
          ),
        );
        _load(forceRefresh: true);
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
      _load(forceRefresh: true);
      return;
    }

    if (n.type == 'app_update' || n.type == 'new_release') {
      AppFlowService.notifySocialDataChanged();
      AppReleaseInfo? rel;
      if (n.targetId != null && n.targetId!.trim().isNotEmpty) {
        rel = await AppUpdateService.fetchReleaseById(n.targetId!);
      }
      if (rel == null) {
        try {
          rel = await AppUpdateService.fetchLatestUpdate();
        } catch (_) {
          rel = await AppUpdateService.getCachedLatestUpdate();
        }
      }
      if (!mounted) return;
      if (rel != null) {
        await AppUpdateService.showUpdateDialog(context, rel);
      } else {
        await AppUpdateService.openNouveautesPage();
      }
      return;
    }

    if (n.type == 'content_report') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AdminReportsPage()),
      );
      _load(forceRefresh: true);
      return;
    }

    if (n.type == 'subject_request') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SubjectRequestsAdminPage(
            focusRequestId: n.targetId,
          ),
        ),
      );
      _load(forceRefresh: true);
      return;
    }

    if (n.type == 'course_shared') {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SharedCoursesInboxPage()),
      );
      _load(forceRefresh: true);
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
      _load(forceRefresh: true);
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

    final content = Column(
      children: [
        if (widget.embedded && unreadCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: _markAllRead,
                  icon: const Icon(Icons.done_all_rounded, size: 18),
                  label: Text(context.t('social_chat.mark_all_read')),
                ),
              ],
            ),
          ),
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
                      context.t('social_chat.notif_offline_banner'),
                      style: context.text.bodySmall,
                    ),
                  ),
                  TextButton(
                    onPressed: _load,
                    child: Text(context.t('common.retry')),
                  ),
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
              labels: _NotifFilter.values
                  .map((f) => context.t(f.labelKey))
                  .toList(),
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
                ? AppEmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: context.t('social_chat.no_notifications_title'),
                    subtitle: context.t('social_chat.no_notifications_sub'),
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
                          _sectionLabel(context.t('community.today')),
                          ...today.map(_buildNotifCard),
                        ],
                        if (thisWeek.isNotEmpty) ...[
                          _sectionLabel(
                            context.t('social_chat.section_this_week'),
                          ),
                          ...thisWeek.map(_buildNotifCard),
                        ],
                        if (older.isNotEmpty) ...[
                          _sectionLabel(context.t('social_chat.section_older')),
                          ...older.map(_buildNotifCard),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      );

    if (widget.embedded) return content;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Row(
          children: [
            Text(
              context.t('nav.notifications'),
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
              label: Text(context.t('social_chat.mark_all_read')),
            ),
        ],
      ),
      body: content,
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
    final (icon, tone, tag) = _styleFor(context, n.type);
    final accent = _accentForTone(tone, c);
    final isUpdateNotif = n.type == 'app_update' || n.type == 'new_release';
    final isActionable =
        isUpdateNotif ||
        n.type == 'post_comment' ||
        n.type == 'post_reaction' ||
        n.type == 'friend_request' ||
        n.type == 'friend_accepted' ||
        n.type == 'direct_message' ||
        n.type == 'course_shared' ||
        n.type == 'subject_request' ||
        n.type == 'content_report';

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
              if (isUpdateNotif)
                _buildNgenouUpdateAvatar(c, accent, icon)
              else if (n.actorId != null && n.actorId!.isNotEmpty)
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    UserAvatar(
                      name: (n.actorName != null && n.actorName!.trim().isNotEmpty)
                          ? n.actorName!
                          : n.title,
                      avatarUrl: n.actorAvatarUrl,
                      radius: 23,
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: c.cardSurface,
                            width: 2,
                          ),
                        ),
                        child: Icon(icon, color: Colors.white, size: 11.5),
                      ),
                    ),
                  ],
                )
              else
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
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
                          _relativeTime(context, n.createdAt),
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

  Widget _buildNgenouUpdateAvatar(
    AppColorTokens c,
    Color accent,
    IconData badgeIcon,
  ) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 46,
          height: 46,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: const Color(0xFF101B3A),
            shape: BoxShape.circle,
            border: Border.all(
              color: accent.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Image.asset(
            'assets/images/desktop_app_icon.png',
            fit: BoxFit.contain,
          ),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: accent,
              shape: BoxShape.circle,
              border: Border.all(color: c.cardSurface, width: 2),
            ),
            child: Icon(badgeIcon, color: Colors.white, size: 11.5),
          ),
        ),
      ],
    );
  }
}
