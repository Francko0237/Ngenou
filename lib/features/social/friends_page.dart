import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/app_flow_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/direct_messages_service.dart';
import '../../core/services/presence_service.dart';
import '../../core/services/social_friends_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/social_unread_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/user_avatar.dart';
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
  bool _isLoadingData = false;
  String? _loadedForUid;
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
    AppFlowService.socialDataVersionNotifier.addListener(_onExternalDataRefresh);
    AppFlowService.overlaysBlockingNotifier.addListener(_onExternalDataRefresh);
    _load();
  }

  @override
  void dispose() {
    AppFlowService.socialDataVersionNotifier.removeListener(_onExternalDataRefresh);
    AppFlowService.overlaysBlockingNotifier.removeListener(_onExternalDataRefresh);
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onExternalDataRefresh() {
    if (!mounted || AppFlowService.overlaysBlockingNotifier.value) return;
    final uid = AuthService.currentUser?.id;
    if (uid != _loadedForUid) {
      setState(() {
        _entries = [];
        _conversations = [];
        _searchResults = [];
      });
      _load(forceRefresh: true);
      return;
    }
    _load(forceRefresh: _entries.isEmpty && _conversations.isEmpty);
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_isLoadingData && !forceRefresh) return;
    _isLoadingData = true;
    final uid = AuthService.currentUser?.id;
    _loadedForUid = uid;
    try {
      // 1. Hydratation instantanée depuis le cache local (zéro spinner au retour d'une conversation)
      if (_entries.isEmpty && _conversations.isEmpty) {
        final cachedResults = await Future.wait([
          SocialFriendsService.getCachedFriendships(),
          DirectMessagesService.getCachedConversations(),
        ]);
        final cachedEntries = cachedResults[0] as List<FriendshipEntry>;
        final cachedConvs = cachedResults[1] as List<DirectConversationSummary>;
        if (mounted && (cachedEntries.isNotEmpty || cachedConvs.isNotEmpty)) {
          setState(() {
            _entries = cachedEntries;
            _conversations = cachedConvs;
            _loading = false;
          });
        }
      }

      // Ne jamais afficher de spinner si on a déjà des amis/conversations en mémoire
      final showLoader = _entries.isEmpty && _conversations.isEmpty;
      if (showLoader && mounted) setState(() => _loading = true);

      final results = await Future.wait([
        SocialFriendsService.fetchMyFriendships(forceRefresh: forceRefresh),
        SocialFriendsService.searchUsers('').catchError((_) => _searchResults),
        DirectMessagesService.fetchConversations().catchError(
          (_) => _conversations,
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
      SocialUnreadService.instance.refresh();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    } finally {
      _isLoadingData = false;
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

  void _openChat(PublicProfile user) => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => DirectChatPage(otherUser: user)),
  ).then((_) => _load());

  void _openProfile(PublicProfile user) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          PublicProfilePage(userId: user.id, initialName: user.username),
    ),
  ).then((_) => _load());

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

  Widget _friendBadge(FriendshipStatus status) {
    final (tone, label) = switch (status) {
      FriendshipStatus.accepted => (
        AppSemanticTone.success,
        context.t('community.friends_badge'),
      ),
      FriendshipStatus.pendingSent => (
        AppSemanticTone.warning,
        context.t('social_chat.friend_status_sent'),
      ),
      FriendshipStatus.pendingReceived => (
        AppSemanticTone.info,
        context.t('social_chat.friend_status_received'),
      ),
      FriendshipStatus.none => (
        AppSemanticTone.primary,
        context.t('social_chat.friend_status_none'),
      ),
    };
    return AppBadge(label: label, tone: tone);
  }

  @override
  Widget build(BuildContext context) {
    final unreadService = context.watch<SocialUnreadService>();
    final friends = _entries.where((e) => e.status == 'accepted').toList();
    final requests = _entries.where((e) => e.status == 'pending').toList();
    final unreadTotal = unreadService.totalDmUnread > 0
        ? unreadService.totalDmUnread
        : _conversations.fold<int>(0, (sum, cv) => sum + cv.unreadCount);
    final pendingReqBadge = unreadService.pendingFriendRequests > 0
        ? unreadService.pendingFriendRequests
        : requests.where((r) => r.isIncoming).length;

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
                context.t('social_chat.tab_messages'),
                context.t('social_chat.tab_friends_count', {
                  'count': '${friends.length}',
                }),
                context.t('social_chat.tab_requests_count', {
                  'count': '${requests.length}',
                }),
                context.t('common.search'),
              ],
              badgeCounts: [unreadTotal, 0, pendingReqBadge, 0],
              selectedIndex: _tabIndex,
              scrollable: true,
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
      backgroundColor: context.colors.background,
      appBar: AppBar(
        title: Text(
          context.t('community.friends_messages'),
          style: context.text.titleLarge?.copyWith(fontSize: 19),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: content,
    );
  }

  // ── Onglet Messages ────────────────────────────────────────────────────────
  Widget _avatarWithPresence(PublicProfile user, {double radius = 22}) {
    final isOnline = context.watch<PresenceService>().isOnline(user.id);
    final c = context.colors;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        UserAvatar(
          name: user.username,
          avatarUrl: user.avatarUrl,
          radius: radius,
        ),
        if (isOnline)
          Positioned(
            right: -1,
            bottom: -1,
            child: Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: c.success,
                shape: BoxShape.circle,
                border: Border.all(color: c.cardSurface, width: 2),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMessagesTab() {
    if (_conversations.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          children: [
            const SizedBox(height: 36),
            AppEmptyState(
              icon: Icons.chat_bubble_outline_rounded,
              title: context.t('social_chat.no_conversations_title'),
              subtitle: context.t('social_chat.no_conversations_sub'),
              actionLabel: context.t('common.search'),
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
      onRefresh: () => _load(forceRefresh: true),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: _conversations.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (_, idx) {
          final cv = _conversations[idx];
          final u = cv.otherUser;
          return AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.cardPadding - 4,
              vertical: AppSpacing.sm + 2,
            ),
            onTap: () => _openChat(u),
            child: Row(
              children: [
                _avatarWithPresence(u, radius: 22),
                const SizedBox(width: AppSpacing.sm + 4),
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
                              style: context.text.titleSmall?.copyWith(
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs + 2),
                          _friendBadge(cv.friendshipStatus),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        cv.lastMessage.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium?.copyWith(
                          fontWeight: cv.unreadCount > 0
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: cv.unreadCount > 0
                              ? context.colors.textPrimary
                              : context.colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _buildMessageMeta(cv),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildMessageMeta(DirectConversationSummary cv) {
    final c = context.colors;
    final myUid = AuthService.currentUser?.id;
    final u = cv.otherUser;
    if (u.id.isEmpty) {
      return const SizedBox.shrink();
    }
    final m = cv.lastMessage;
    final local = m.createdAt.toLocal();
    final timeStr =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

    final liveUnread = context.watch<SocialUnreadService>().unreadForUser(u.id);
    final effectiveUnread = liveUnread > 0 ? liveUnread : cv.unreadCount;

    if (effectiveUnread > 0) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            timeStr,
            style: context.text.labelSmall?.copyWith(
              color: c.error,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.error,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              effectiveUnread > 99 ? '99+' : '$effectiveUnread',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                height: 1.0,
              ),
            ),
          ),
        ],
      );
    }

    final isMine = m.senderId == myUid;
    final (statusIcon, statusColor) = isMine
        ? (m.isRead
              ? (Icons.done_all_rounded, c.info)
              : (m.isDelivered
                    ? (Icons.done_all_rounded, c.textSecondary)
                    : (Icons.done_rounded, c.textSecondary)))
        : (Icons.done_all_rounded, c.info);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(timeStr, style: context.text.bodySmall),
        const SizedBox(height: 4),
        Icon(statusIcon, size: 15, color: statusColor),
      ],
    );
  }

  // ── Onglet Amis ────────────────────────────────────────────────────────────
  Widget _buildFriendsList(List<FriendshipEntry> friends) {
    final primary = context.colors.primary;
    if (friends.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          children: [
            const SizedBox(height: 36),
            AppEmptyState(
              icon: Icons.people_outline_rounded,
              title: context.t('social_chat.no_friends_title'),
              subtitle: context.t('social_chat.no_friends_sub'),
              actionLabel: context.t('common.search'),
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
      onRefresh: () => _load(forceRefresh: true),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: friends.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (_, idx) {
          final e = friends[idx];
          return AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.cardPadding - 4,
              vertical: AppSpacing.sm,
            ),
            onTap: () => _openProfile(e.otherUser),
            child: Row(
              children: [
                _avatarWithPresence(e.otherUser, radius: 22),
                const SizedBox(width: AppSpacing.sm + 4),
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
                              style: context.text.titleSmall?.copyWith(
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs + 2),
                          _friendBadge(FriendshipStatus.accepted),
                        ],
                      ),
                      Text(
                        e.otherUser.bio?.isNotEmpty == true
                            ? e.otherUser.bio!
                            : context.t('social_chat.ngenou_learner_bio'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.t('social_chat.write_message_tooltip'),
                  icon: Builder(
                    builder: (btnCtx) {
                      final unread = btnCtx
                          .watch<SocialUnreadService>()
                          .unreadForUser(e.otherUser.id);
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            color: primary,
                          ),
                          if (unread > 0)
                            Positioned(
                              right: -6,
                              top: -5,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minWidth: 16,
                                  minHeight: 16,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: btnCtx.colors.error,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  unread > 99 ? '99+' : '$unread',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.0,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  onPressed: () => _openChat(e.otherUser),
                ),
                IconButton(
                  tooltip: context.t('social_chat.remove_friend_tooltip'),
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

  // ── Onglet Demandes ────────────────────────────────────────────────────────
  Widget _buildRequestsList(List<FriendshipEntry> requests) {
    if (requests.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          children: [
            const SizedBox(height: 36),
            AppEmptyState(
              icon: Icons.mark_email_read_outlined,
              title: context.t('social_chat.no_requests_title'),
              subtitle: context.t('social_chat.no_requests_sub'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.md),
        itemCount: requests.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
        itemBuilder: (_, idx) {
          final e = requests[idx];
          return AppCard(
            onTap: () => _openProfile(e.otherUser),
            child: Row(
              children: [
                _avatarWithPresence(e.otherUser, radius: 22),
                const SizedBox(width: AppSpacing.sm + 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.otherUser.username,
                        style: context.text.titleSmall?.copyWith(fontSize: 14),
                      ),
                      Text(
                        e.isIncoming
                            ? context.t('social_chat.request_received')
                            : context.t('social_chat.request_sent'),
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: context.t('community.message'),
                  icon: const Icon(Icons.chat_bubble_outline_rounded),
                  onPressed: () => _openChat(e.otherUser),
                ),
                if (e.isIncoming) ...[
                  IconButton(
                    tooltip: context.t('community.reject'),
                    icon: Icon(
                      Icons.close_rounded,
                      color: context.colors.error,
                    ),
                    onPressed: () async {
                      await SocialFriendsService.declineRequest(e.friendshipId);
                      _load();
                    },
                  ),
                  IconButton(
                    tooltip: context.t('community.accept'),
                    icon: Icon(
                      Icons.check_rounded,
                      color: context.colors.success,
                    ),
                    onPressed: () async {
                      await SocialFriendsService.acceptRequest(e.friendshipId);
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
                    child: Text(context.t('common.cancel')),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Onglet Recherche ───────────────────────────────────────────────────────
  Widget _buildSearchTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: AppTextField(
            controller: _searchCtrl,
            hintText: context.t('social_chat.search_username_hint'),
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
            onChanged: _runSearch,
          ),
        ),
        Expanded(
          child: _searching
              ? const Center(child: CircularProgressIndicator())
              : _searchResults.isEmpty
              ? AppEmptyState(
                  icon: Icons.person_search_rounded,
                  title: context.t('social_chat.find_classmates_title'),
                  subtitle: context.t('social_chat.find_classmates_sub'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  itemCount: _searchResults.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (_, idx) {
                    final p = _searchResults[idx];
                    final fStatus = _statusForUser(p.id);
                    return AppCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.cardPadding - 4,
                        vertical: AppSpacing.sm,
                      ),
                      onTap: () => _openProfile(p),
                      child: Row(
                        children: [
                          UserAvatar(
                            name: p.username,
                            avatarUrl: p.avatarUrl,
                            radius: 22,
                          ),
                          const SizedBox(width: AppSpacing.sm + 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        p.username,
                                        style: context.text.titleSmall
                                            ?.copyWith(fontSize: 14),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (p.isVerified) ...[
                                      const SizedBox(width: AppSpacing.xs),
                                      Icon(
                                        Icons.verified_rounded,
                                        size: 14,
                                        color: context.colors.info,
                                      ),
                                    ],
                                    const SizedBox(width: AppSpacing.xs + 2),
                                    _friendBadge(fStatus),
                                  ],
                                ),
                                Text(
                                  p.role == 'teacher'
                                      ? context.t(
                                          'social_chat.role_verified_teacher',
                                        )
                                      : context.t('common.learner_fallback'),
                                  style: context.text.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: fStatus == FriendshipStatus.accepted
                                ? context.t('social_chat.write_friend_tooltip')
                                : context.t('social_chat.write_invite_tooltip'),
                            icon: Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: context.colors.primary,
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
