import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_group.dart';
import '../../core/services/app_flow_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_groups_service.dart';
import '../../core/services/social_unread_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import 'group_detail_page.dart';
import 'widgets/group_form_dialog.dart';

class GroupsPage extends StatefulWidget {
  final bool embedded;
  const GroupsPage({super.key, this.embedded = false});

  @override
  State<GroupsPage> createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _tabIndex = 0;
  bool _loading = true;
  bool _isLoadingData = false;
  String? _loadedForUid;
  List<SocialGroup> _groups = [];
  List<GroupInvitationItem> _invitations = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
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
    super.dispose();
  }

  void _onExternalDataRefresh() {
    if (!mounted || AppFlowService.overlaysBlockingNotifier.value) return;
    final uid = AuthService.currentUser?.id;
    if (uid != _loadedForUid) {
      setState(() {
        _groups = [];
        _invitations = [];
      });
      _load(forceRefresh: true);
      return;
    }
    _load(forceRefresh: _groups.isEmpty);
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_isLoadingData && !forceRefresh) return;
    _isLoadingData = true;
    final uid = AuthService.currentUser?.id;
    _loadedForUid = uid;
    try {
      // 1. Hydratation instantanée depuis le cache local (zéro spinner au retour d'un groupe)
      if (_groups.isEmpty && _invitations.isEmpty) {
        final cachedResults = await Future.wait([
          SocialGroupsService.getCachedVisibleGroups(),
          SocialGroupsService.getCachedInvitations(),
        ]);
        final cachedGroups = cachedResults[0] as List<SocialGroup>;
        final cachedInvites = cachedResults[1] as List<GroupInvitationItem>;
        if (mounted && (cachedGroups.isNotEmpty || cachedInvites.isNotEmpty)) {
          setState(() {
            _groups = cachedGroups;
            _invitations = cachedInvites;
            _loading = false;
          });
        }
      }

      // Ne jamais masquer des données déjà affichées derrière un spinner
      final showLoader = _groups.isEmpty && _invitations.isEmpty;
      if (showLoader && mounted) setState(() => _loading = true);

      final results = await Future.wait([
        SocialGroupsService.fetchVisibleGroups(forceRefresh: forceRefresh),
        SocialGroupsService.fetchMyInvitations(forceRefresh: forceRefresh),
      ]);
      if (mounted) {
        setState(() {
          _groups = results[0] as List<SocialGroup>;
          _invitations = results[1] as List<GroupInvitationItem>;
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

  Future<void> _showCreateGroupDialog() async {
    final created = await GroupFormDialog.show(context);
    if (created == true) {
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.group_created_success'),
        );
      }
      _load(forceRefresh: true);
    }
  }

  String _categoryLabel(BuildContext context, GroupCategory cat) {
    return switch (cat) {
      GroupCategory.community => context.t('social_chat.cat_community'),
      GroupCategory.project => context.t('social_chat.cat_project'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final unreadService = context.watch<SocialUnreadService>();
    final myGroups = _groups.where((g) => g.isMember).toList();
    final discoverGroups = _groups.where((g) => !g.isMember).toList();
    final myGroupsUnread = myGroups.fold<int>(
      0,
      (sum, g) => sum + unreadService.unreadForGroup(g.id),
    );
    final invitesBadge = unreadService.pendingGroupInvitations > 0
        ? unreadService.pendingGroupInvitations
        : _invitations.length;

    final bodyContent = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: LayoutBuilder(
            builder: (_, constraints) => Center(
              child: AppTabBar(
                labels: [
                  context.t('social_chat.tab_my_groups_count', {
                    'count': '${myGroups.length}',
                  }),
                  context.t('social_chat.tab_discover_count', {
                    'count': '${discoverGroups.length}',
                  }),
                  context.t('social_chat.tab_invitations_count', {
                    'count': '${_invitations.length}',
                  }),
                ],
                badgeCounts: [myGroupsUnread, 0, invitesBadge],
                selectedIndex: _tabIndex,
                scrollable: constraints.maxWidth < 380,
                onChanged: (idx) {
                  setState(() => _tabIndex = idx);
                  _tabController.animateTo(idx);
                },
              ),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildGroupList(
                      myGroups,
                      empty: context.t('social_chat.my_groups_empty'),
                    ),
                    _buildGroupList(
                      discoverGroups,
                      empty: context.t('social_chat.discover_groups_empty'),
                    ),
                    _buildInvitationsList(),
                  ],
                ),
        ),
      ],
    );

    if (widget.embedded) {
      return Stack(
        children: [
          bodyContent,
          Positioned(
            left: AppSpacing.md,
            bottom: AppSpacing.md,
            child: FloatingActionButton.extended(
              heroTag: 'create_group_embedded_fab',
              onPressed: _showCreateGroupDialog,
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
              elevation: 3,
              shape: const StadiumBorder(),
              icon: const Icon(Icons.group_add_rounded, size: 19),
              label: Text(
                context.t('community.create_group'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          context.t('social_chat.groups_page_title'),
          style: context.text.titleLarge?.copyWith(fontSize: 19),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showCreateGroupDialog,
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        icon: const Icon(Icons.group_add_rounded),
        label: Text(context.t('social_chat.create_short')),
      ),
      body: bodyContent,
    );
  }

  Widget _buildGroupList(List<SocialGroup> list, {required String empty}) {
    final c = context.colors;
    if (list.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(forceRefresh: true),
        child: ListView(
          children: [
            const SizedBox(height: 36),
            AppEmptyState(
              icon: Icons.groups_outlined,
              title: context.t('social_chat.no_group_here'),
              subtitle: empty,
              actionLabel: context.t('community.create_group'),
              onAction: _showCreateGroupDialog,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          90,
        ),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm + 2),
        itemBuilder: (_, idx) {
          final g = list[idx];
          final unreadCount = context.watch<SocialUnreadService>().unreadForGroup(g.id);
          final memberLabel = g.membersCount > 1
              ? context.t('social_chat.member_many', {
                  'count': '${g.membersCount}',
                })
              : context.t('social_chat.member_one', {
                  'count': '${g.membersCount}',
                });
          return AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md - 2,
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => GroupDetailPage(group: g)),
            ).then((_) => _load()),
            child: Row(
              children: [
                UserAvatar(name: g.name, avatarUrl: g.coverUrl, radius: 21),
                const SizedBox(width: AppSpacing.md - 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              g.name,
                              style: context.text.titleSmall?.copyWith(
                                fontSize: 14,
                                fontWeight: unreadCount > 0
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          AppBadge(
                            label: _categoryLabel(context, g.category),
                            tone: g.category == GroupCategory.project
                                ? AppSemanticTone.info
                                : AppSemanticTone.primary,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.people_outline_rounded,
                            size: 13.5,
                            color: c.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            memberLabel,
                            style: context.text.bodySmall?.copyWith(
                              fontSize: 12,
                              color: c.textSecondary,
                            ),
                          ),
                          if (g.visibility == GroupVisibility.private) ...[
                            const SizedBox(width: 10),
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 12.5,
                              color: c.textSecondary,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              context.t('social_chat.vis_private'),
                              style: context.text.bodySmall?.copyWith(
                                fontSize: 12,
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                if (unreadCount > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.error,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      unreadCount > 99 ? '99+' : '$unreadCount',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.0,
                      ),
                    ),
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: c.textSecondary,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildInvitationsList() {
    final c = context.colors;
    if (_invitations.isEmpty) {
      return AppEmptyState(
        icon: Icons.mail_outline_rounded,
        title: context.t('social_chat.no_invitations_title'),
        subtitle: context.t('social_chat.no_invitations_sub'),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _invitations.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (_, idx) {
        final inv = _invitations[idx];
        return AppCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(inv.groupName, style: context.text.titleSmall),
                    const SizedBox(height: 3),
                    Text(
                      context.t('social_chat.invited_by', {
                        'name': inv.inviterName,
                      }),
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: context.t('community.reject'),
                icon: Icon(Icons.close_rounded, color: c.error),
                onPressed: () async {
                  await SocialGroupsService.respondInvitation(
                    invitationId: inv.id,
                    accept: false,
                  );
                  _load();
                },
              ),
              IconButton(
                tooltip: context.t('community.accept'),
                icon: Icon(Icons.check_rounded, color: c.success),
                onPressed: () async {
                  await SocialGroupsService.respondInvitation(
                    invitationId: inv.id,
                    accept: true,
                  );
                  _load();
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
