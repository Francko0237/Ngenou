import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/social_post.dart';
import '../../core/services/admin_dashboard_service.dart';
import '../../core/services/presence_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../social/post_detail_page.dart';
import '../social/public_profile_page.dart';
import 'admin_reports_page.dart';
import 'app_feedback_admin_page.dart';
import 'media_sources_admin_page.dart';
import 'teacher_requests_admin_page.dart';

/// Palette sémantique dédiée à la console d'administration Ngenou.
class _AdminPalette {
  final Color live;
  final Color indigo;
  final Color violet;
  final Color rose;
  final Color amber;
  final Color cyan;
  final List<Color> headerGradient;

  const _AdminPalette({
    required this.live,
    required this.indigo,
    required this.violet,
    required this.rose,
    required this.amber,
    required this.cyan,
    required this.headerGradient,
  });

  static _AdminPalette of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const _AdminPalette(
        live: Color(0xFF34D399),
        indigo: Color(0xFF818CF8),
        violet: Color(0xFFA78BFA),
        rose: Color(0xFFFB7185),
        amber: Color(0xFFFBBF24),
        cyan: Color(0xFF38BDF8),
        headerGradient: [
          Color(0xFF11132E),
          Color(0xFF1E1B4B),
          Color(0xFF1E3A8A),
        ],
      );
    }
    return const _AdminPalette(
      live: Color(0xFF10B981),
      indigo: Color(0xFF4F46E5),
      violet: Color(0xFF7C3AED),
      rose: Color(0xFFE11D48),
      amber: Color(0xFFD97706),
      cyan: Color(0xFF0284C7),
      headerGradient: [
        Color(0xFF262066),
        Color(0xFF3730A3),
        Color(0xFF1D4ED8),
      ],
    );
  }
}

class AdminCommandCenterPage extends StatefulWidget {
  final bool embedded;
  final int initialSection;

  const AdminCommandCenterPage({
    super.key,
    this.embedded = false,
    this.initialSection = 0,
  });

  @override
  State<AdminCommandCenterPage> createState() => _AdminCommandCenterPageState();
}

class _AdminCommandCenterPageState extends State<AdminCommandCenterPage>
    with SingleTickerProviderStateMixin {
  int _section = 0; // 0=Cockpit, 1=Members, 2=Posts, 3=Moderation, 4=Ecosystem
  int _modSubTab = 0; // 0=Reports, 1=Teachers
  int _ecoSubTab = 0; // 0=Feedback, 1=Media, 2=Releases

  bool _loading = true;
  bool _refreshing = false;
  AdminDashboardSnapshot? _snapshot;
  final Map<String, AdminMemberRecord> _extraOnlineProfiles = {};
  final Set<String> _requestedOnlineIds = {};

  final TextEditingController _memberSearchCtrl = TextEditingController();
  String _memberQuery = '';
  String _memberFilter = 'all'; // all | online | teacher | student | admin

  final TextEditingController _postSearchCtrl = TextEditingController();
  String _postQuery = '';
  String _postFilter = 'all'; // all | flagged | question | discovery | project_showcase | discussion

  late final AnimationController _pulseCtrl;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection.clamp(0, 4);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);
    // Rafraîchit les durées "en ligne depuis X min" chaque minute
    _clockTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted) setState(() {});
    });
    _loadSnapshot();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _clockTimer?.cancel();
    _memberSearchCtrl.dispose();
    _postSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSnapshot({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        if (_snapshot == null) {
          _loading = true;
        } else {
          _refreshing = true;
        }
      });
    }
    try {
      final snap = await AdminDashboardService.fetchSnapshot(
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _snapshot = snap;
          _loading = false;
          _refreshing = false;
        });
        _hydrateMissingOnlineProfiles(PresenceService.instance.onlineUserIds);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _hydrateMissingOnlineProfiles(Set<String> onlineIds) async {
    final known = {
      for (final m in _snapshot?.members ?? const <AdminMemberRecord>[]) m.id,
      ..._extraOnlineProfiles.keys,
      ..._requestedOnlineIds,
    };
    final missing = onlineIds
        .where((id) => id.isNotEmpty && !known.contains(id))
        .toList();
    if (missing.isEmpty) return;
    _requestedOnlineIds.addAll(missing);
    final fetched = await AdminDashboardService.fetchMissingOnlineProfiles(
      missing,
    );
    if (!mounted || fetched.isEmpty) return;
    setState(() {
      for (final m in fetched) {
        _extraOnlineProfiles[m.id] = m;
      }
    });
  }

  List<AdminMemberRecord> _resolveOnlineVisitors(Set<String> onlineIds) {
    final byId = <String, AdminMemberRecord>{
      for (final m in _snapshot?.members ?? const <AdminMemberRecord>[]) m.id: m,
      ..._extraOnlineProfiles,
    };
    final list = <AdminMemberRecord>[];
    for (final uid in onlineIds) {
      if (uid.isEmpty) continue;
      final existing = byId[uid];
      if (existing != null) {
        list.add(existing);
      } else {
        list.add(
          AdminMemberRecord(
            id: uid,
            username: context.t('admin.hub_visitor_loading'),
            role: 'student',
            createdAt: DateTime.now(),
          ),
        );
      }
    }
    list.sort((a, b) {
      final sa = PresenceService.instance.onlineSince(a.id);
      final sb = PresenceService.instance.onlineSince(b.id);
      if (sa != null && sb != null) return sb.compareTo(sa);
      return a.username.toLowerCase().compareTo(b.username.toLowerCase());
    });
    return list;
  }

  String _formatOnlineDuration(BuildContext context, DateTime? since) {
    if (since == null) return context.t('admin.hub_online_now');
    final mins = DateTime.now().toUtc().difference(since.toUtc()).inMinutes;
    if (mins < 1) return context.t('admin.hub_online_just_now');
    if (mins < 60) {
      return context.t('admin.hub_online_mins', {'count': '$mins'});
    }
    final hrs = mins ~/ 60;
    return context.t('admin.hub_online_hours', {'count': '$hrs'});
  }

  String _formatShortDate(DateTime dt) {
    final l = dt.toLocal();
    return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')}/${l.year}';
  }

  String _roleLabel(BuildContext context, String role) => switch (role) {
    'admin' => context.t('admin.hub_role_admin'),
    'teacher' => context.t('admin.hub_role_teacher'),
    _ => context.t('admin.hub_role_student'),
  };

  Color _roleColor(_AdminPalette pal, String role) => switch (role) {
    'admin' => pal.violet,
    'teacher' => pal.amber,
    _ => pal.indigo,
  };

  String _levelLabel(BuildContext context, String? level) =>
      switch ((level ?? '').toLowerCase()) {
        'primaire' => context.t('auth.level_primary'),
        'secondaire' ||
        'college' ||
        'lycee' => context.t('auth.level_secondary'),
        'superieur' => context.t('auth.level_higher'),
        _ => context.t('admin.hub_level_unset'),
      };

  String _postTypeLabel(BuildContext context, PostType t) => switch (t) {
    PostType.question => context.t('admin.hub_post_filter_questions'),
    PostType.projectShowcase => context.t('admin.hub_post_filter_projects'),
    PostType.discussion => context.t('admin.hub_post_filter_discussions'),
    PostType.discovery => context.t('admin.hub_post_filter_discoveries'),
  };

  Color _postTypeColor(_AdminPalette pal, PostType t) => switch (t) {
    PostType.question => pal.amber,
    PostType.projectShowcase => pal.cyan,
    PostType.discussion => pal.indigo,
    PostType.discovery => pal.violet,
  };

  Future<void> _confirmPromoteTeacher(AdminMemberRecord m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('admin.hub_promote_title')),
        content: Text(
          ctx.tRead('admin.hub_promote_body', {'name': m.username}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('admin.hub_promote_action')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AdminDashboardService.promoteToTeacher(m.id);
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('admin.hub_promote_success', {'name': m.username}),
        );
      }
      await _loadSnapshot(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _confirmRevokeTeacher(AdminMemberRecord m) async {
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('social_chat.revoke_teacher_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ctx.tRead('social_chat.revoke_teacher_body', {
                'name': m.username,
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonCtrl,
              decoration: InputDecoration(
                labelText: ctx.tRead('social_chat.revoke_teacher_reason_label'),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('social_chat.revoke_teacher_action')),
          ),
        ],
      ),
    );
    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();
    if (ok != true || !mounted) return;
    try {
      await AdminDashboardService.revokeTeacher(m.id, reason: reason);
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('social_chat.revoke_teacher_success', {
            'name': m.username,
          }),
        );
      }
      await _loadSnapshot(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _confirmDeletePost(AdminPostRecord rec) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('admin.hub_delete_post_title')),
        content: Text(ctx.tRead('admin.hub_delete_post_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('common.delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AdminDashboardService.deletePost(rec.post.id);
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('admin.hub_delete_post_success'),
        );
      }
      await _loadSnapshot(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _openReleaseDialog({AdminReleaseRecord? existing}) async {
    final versionNameCtrl = TextEditingController(
      text: existing?.versionName ?? '',
    );
    final versionCodeCtrl = TextEditingController(
      text: existing != null
          ? '${existing.versionCode}'
          : '${(_snapshot?.releases.isNotEmpty == true ? _snapshot!.releases.first.versionCode : 1) + 1}',
    );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final apkUrlCtrl = TextEditingController(text: existing?.apkUrl ?? '');
    bool forceUpdate = existing?.forceUpdate ?? false;
    bool isPublished = existing?.isPublished ?? true;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(
            existing == null
                ? ctx.tRead('admin.hub_release_new_title')
                : ctx.tRead('admin.hub_release_edit_title'),
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: versionNameCtrl,
                          decoration: InputDecoration(
                            labelText: ctx.tRead('admin.hub_release_version'),
                            hintText: '1.2.0',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: versionCodeCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: ctx.tRead('admin.hub_release_code'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: ctx.tRead('admin.hub_release_title_label'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: ctx.tRead('admin.hub_release_notes_label'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: apkUrlCtrl,
                    decoration: InputDecoration(
                      labelText: ctx.tRead('admin.hub_release_apk_label'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ctx.tRead('admin.hub_release_force')),
                    value: forceUpdate,
                    onChanged: (v) => setDlg(() => forceUpdate = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(ctx.tRead('admin.hub_release_publish_now')),
                    value: isPublished,
                    onChanged: (v) => setDlg(() => isPublished = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.tRead('common.cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (versionNameCtrl.text.trim().isEmpty ||
                    titleCtrl.text.trim().isEmpty) {
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(ctx.tRead('common.save')),
            ),
          ],
        ),
      ),
    );

    final vName = versionNameCtrl.text.trim();
    final vCode = int.tryParse(versionCodeCtrl.text.trim()) ?? 0;
    final title = titleCtrl.text.trim();
    final notes = notesCtrl.text.trim();
    final apkUrl = apkUrlCtrl.text.trim();
    versionNameCtrl.dispose();
    versionCodeCtrl.dispose();
    titleCtrl.dispose();
    notesCtrl.dispose();
    apkUrlCtrl.dispose();

    if (saved != true || !mounted) return;
    try {
      await AdminDashboardService.createOrUpdateRelease(
        id: existing?.id,
        versionCode: vCode,
        versionName: vName,
        title: title,
        notes: notes,
        apkUrl: apkUrl,
        forceUpdate: forceUpdate,
        isPublished: isPublished,
      );
      if (mounted) {
        showUserSuccessSnackBar(
          context,
          context.tRead('admin.hub_release_saved'),
        );
      }
      await _loadSnapshot(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  Future<void> _confirmDeleteRelease(AdminReleaseRecord rel) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('admin.hub_release_delete_title')),
        content: Text(
          ctx.tRead('admin.hub_release_delete_body', {
            'version': rel.versionName,
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: ctx.colors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('common.delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AdminDashboardService.deleteRelease(rel.id);
      await _loadSnapshot(forceRefresh: true);
    } catch (e) {
      if (mounted) showUserErrorSnackBar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pal = _AdminPalette.of(context);
    final presence = context.watch<PresenceService>();
    final onlineIds = presence.onlineUserIds;
    if (onlineIds.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _hydrateMissingOnlineProfiles(onlineIds);
      });
    }
    final onlineVisitors = _resolveOnlineVisitors(onlineIds);
    final snap = _snapshot;
    const maxWidth = 1180.0;

    final body = Column(
      children: [
        // ── En-tête exécutif + Alerte urgente + Barre des 5 espaces ──────────
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                context.isDesktop ? AppSpacing.lg : AppSpacing.md,
                AppSpacing.sm + 2,
                context.isDesktop ? AppSpacing.lg : AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildExecutiveHeader(pal, onlineVisitors.length),
                  if (snap != null) ...[
                    const SizedBox(height: 10),
                    _buildUrgentStrip(pal, snap),
                  ],
                  const SizedBox(height: 12),
                  _buildWorkspaceBar(pal, onlineVisitors.length, snap),
                ],
              ),
            ),
          ),
        ),
        // ── Espace de travail actif ──────────────────────────────────────────
        Expanded(
          child: _loading && snap == null
              ? const Center(child: CircularProgressIndicator())
              : switch (_section) {
                  0 => _buildCockpitSection(pal, snap!, onlineVisitors),
                  1 => _buildMembersSection(pal, snap!, onlineIds),
                  2 => _buildPostsSection(pal, snap!, onlineIds),
                  3 => _buildModerationSection(pal, snap),
                  _ => _buildEcosystemSection(pal, snap),
                },
        ),
      ],
    );

    if (widget.embedded) {
      return ColoredBox(color: c.background, child: body);
    }

    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(child: body),
    );
  }

  Widget _buildExecutiveHeader(_AdminPalette pal, int liveCount) {
    final isWide = context.screenWidth >= 700;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: pal.headerGradient,
        ),
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: [
          BoxShadow(
            color: pal.headerGradient.last.withValues(alpha: 0.28),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: -50,
            right: -30,
            child: IgnorePointer(
              child: Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      pal.violet.withValues(alpha: 0.34),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            left: -20,
            child: IgnorePointer(
              child: Container(
                width: 160,
                height: 160,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      pal.live.withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isWide ? 22 : 16,
              vertical: isWide ? 18 : 14,
            ),
            child: Row(
              children: [
                if (!widget.embedded && Navigator.of(context).canPop()) ...[
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.24),
                        ),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(
                                AppRadius.pill,
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.admin_panel_settings_rounded,
                                  size: 13,
                                  color: pal.amber,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  context.t('admin.hub_badge'),
                                  style: context.text.labelSmall?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Pill visiteur actif en direct avec point pulsant
                          InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            onTap: () => setState(() {
                              _section = 1;
                              _memberFilter = 'online';
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: pal.live.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.pill,
                                ),
                                border: Border.all(
                                  color: pal.live.withValues(alpha: 0.55),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedBuilder(
                                    animation: _pulseCtrl,
                                    builder: (_, __) => Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: pal.live,
                                        boxShadow: [
                                          BoxShadow(
                                            color: pal.live.withValues(
                                              alpha:
                                                  0.3 + _pulseCtrl.value * 0.6,
                                            ),
                                            blurRadius:
                                                4 + _pulseCtrl.value * 6,
                                            spreadRadius:
                                                _pulseCtrl.value * 1.5,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    context.t('admin.hub_live_badge', {
                                      'count': '$liveCount',
                                    }),
                                    style: context.text.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.t('admin.hub_title'),
                        style: context.text.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontSize: isWide ? 24 : 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.t('admin.hub_subtitle'),
                        style: context.text.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.80),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                InkWell(
                  onTap: _refreshing
                      ? null
                      : () => _loadSnapshot(forceRefresh: true),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  child: Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: isWide ? 14 : 10,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_refreshing)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        else
                          const Icon(
                            Icons.refresh_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        if (isWide) ...[
                          const SizedBox(width: 6),
                          Text(
                            context.t('common.refresh'),
                            style: context.text.labelLarge?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUrgentStrip(_AdminPalette pal, AdminDashboardSnapshot snap) {
    final alerts = <Widget>[];
    if (snap.pendingReportsCount > 0) {
      alerts.add(
        _alertChip(
          color: pal.rose,
          icon: Icons.flag_rounded,
          label: context.t('admin.hub_alert_reports', {
            'count': '${snap.pendingReportsCount}',
          }),
          onTap: () => setState(() {
            _section = 3;
            _modSubTab = 0;
          }),
        ),
      );
    }
    if (snap.pendingTeacherRequestsCount > 0) {
      alerts.add(
        _alertChip(
          color: pal.amber,
          icon: Icons.school_rounded,
          label: context.t('admin.hub_alert_teachers', {
            'count': '${snap.pendingTeacherRequestsCount}',
          }),
          onTap: () => setState(() {
            _section = 3;
            _modSubTab = 1;
          }),
        ),
      );
    }
    if (snap.newFeedbackCount > 0) {
      alerts.add(
        _alertChip(
          color: pal.cyan,
          icon: Icons.rate_review_rounded,
          label: context.t('admin.hub_alert_feedback', {
            'count': '${snap.newFeedbackCount}',
          }),
          onTap: () => setState(() {
            _section = 4;
            _ecoSubTab = 0;
          }),
        ),
      );
    }

    if (alerts.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: pal.live.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: pal.live.withValues(alpha: 0.28)),
        ),
        child: Row(
          children: [
            Icon(Icons.verified_rounded, size: 17, color: pal.live),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.t('admin.hub_all_clear'),
                style: context.text.bodySmall?.copyWith(
                  color: pal.live,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Wrap(spacing: 8, runSpacing: 8, children: alerts);
  }

  Widget _alertChip({
    required Color color,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelSmall?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 3),
              Icon(Icons.chevron_right_rounded, size: 15, color: color),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWorkspaceBar(
    _AdminPalette pal,
    int liveCount,
    AdminDashboardSnapshot? snap,
  ) {
    final modBadge =
        (snap?.pendingReportsCount ?? 0) +
        (snap?.pendingTeacherRequestsCount ?? 0);
    final ecoBadge = snap?.newFeedbackCount ?? 0;

    final tabs = [
      (
        icon: Icons.space_dashboard_rounded,
        label: context.t('admin.hub_tab_overview'),
        color: pal.indigo,
        badge: 0,
      ),
      (
        icon: Icons.groups_2_rounded,
        label: context.t('admin.hub_tab_members'),
        color: pal.live,
        badge: liveCount,
      ),
      (
        icon: Icons.dynamic_feed_rounded,
        label: context.t('admin.hub_tab_posts'),
        color: pal.violet,
        badge: 0,
      ),
      (
        icon: Icons.gavel_rounded,
        label: context.t('admin.hub_tab_moderation'),
        color: pal.rose,
        badge: modBadge,
      ),
      (
        icon: Icons.layers_rounded,
        label: context.t('admin.hub_tab_ecosystem'),
        color: pal.cyan,
        badge: ecoBadge,
      ),
    ];

    final c = context.colors;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final t = tabs[i];
          final active = _section == i;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: active ? t.color : c.cardSurface,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              child: InkWell(
                onTap: () => setState(() => _section = i),
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(
                      color: active ? t.color : c.border,
                      width: 1.1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        t.icon,
                        size: 16,
                        color: active ? Colors.white : t.color,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        t.label,
                        style: context.text.labelLarge?.copyWith(
                          color: active ? Colors.white : c.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                      if (t.badge > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? Colors.white.withValues(alpha: 0.25)
                                : t.color.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            '${t.badge}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: active ? Colors.white : t.color,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── SECTION 0 : COCKPIT (VUE D'ENSEMBLE) ───────────────────────────────────

  Widget _buildCockpitSection(
    _AdminPalette pal,
    AdminDashboardSnapshot snap,
    List<AdminMemberRecord> onlineVisitors,
  ) {
    final c = context.colors;
    final hPad = context.isDesktop ? AppSpacing.lg : AppSpacing.md;
    final isWide = context.screenWidth >= 960;

    return RefreshIndicator(
      color: pal.indigo,
      onRefresh: () => _loadSnapshot(forceRefresh: true),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 96),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Grille KPI colorée ────────────────────────────────────────
                LayoutBuilder(
                  builder: (_, constraints) {
                    final cols = constraints.maxWidth >= 920
                        ? 3
                        : (constraints.maxWidth >= 500 ? 2 : 2);
                    const gap = 12.0;
                    final cardW =
                        (constraints.maxWidth - gap * (cols - 1)) / cols;
                    final kpis = [
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_online'),
                        value: '${onlineVisitors.length}',
                        pill: context.t('admin.hub_kpi_online_pill'),
                        icon: Icons.radar_rounded,
                        color: pal.live,
                        onTap: () => setState(() {
                          _section = 1;
                          _memberFilter = 'online';
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_users'),
                        value: '${snap.totalUsers}',
                        pill: '+${snap.newUsers7d} / 7j',
                        icon: Icons.people_alt_rounded,
                        color: pal.indigo,
                        onTap: () => setState(() {
                          _section = 1;
                          _memberFilter = 'all';
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_posts'),
                        value: '${snap.totalPosts}',
                        pill: '+${snap.newPosts7d} / 7j',
                        icon: Icons.article_rounded,
                        color: pal.violet,
                        onTap: () => setState(() => _section = 2),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_reports'),
                        value: '${snap.pendingReportsCount}',
                        pill: '${snap.totalReportsCount} total',
                        icon: Icons.shield_outlined,
                        color: pal.rose,
                        onTap: () => setState(() {
                          _section = 3;
                          _modSubTab = 0;
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_teachers'),
                        value: '${snap.teachersCount}',
                        pill: '${snap.pendingTeacherRequestsCount} en attente',
                        icon: Icons.co_present_rounded,
                        color: pal.amber,
                        onTap: () => setState(() {
                          _section = 3;
                          _modSubTab = 1;
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_ecosystem'),
                        value: '${snap.publicCoursesCount}',
                        pill:
                            '${snap.groupsCount} grp • ${snap.averageRating.toStringAsFixed(1)}★',
                        icon: Icons.hub_rounded,
                        color: pal.cyan,
                        onTap: () => setState(() => _section = 4),
                      ),
                    ];
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final k in kpis)
                          SizedBox(
                            width: cardW,
                            child: _buildKpiCard(k),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // ── Visiteurs actifs en direct (avec leurs noms !) ───────────
                _buildLiveVisitorsPanel(pal, onlineVisitors),
                const SizedBox(height: 16),

                // ── Graphique 7 jours + Répartition ──────────────────────────
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 6,
                        child: _buildActivityChartCard(pal, snap),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 5,
                        child: _buildDistributionCard(pal, snap),
                      ),
                    ],
                  )
                else ...[
                  _buildActivityChartCard(pal, snap),
                  const SizedBox(height: 14),
                  _buildDistributionCard(pal, snap),
                ],
                const SizedBox(height: 16),

                // ── Aperçu rapide des dernières publications ─────────────────
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.dynamic_feed_rounded,
                            size: 19,
                            color: pal.violet,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              context.t('admin.hub_recent_posts_title'),
                              style: context.text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _section = 2),
                            child: Text(context.t('admin.hub_see_all')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (snap.recentPosts.isEmpty)
                        Text(
                          context.t('admin.hub_posts_empty'),
                          style: context.text.bodySmall?.copyWith(
                            color: c.textSecondary,
                          ),
                        )
                      else
                        for (final rec in snap.recentPosts.take(4)) ...[
                          _buildCompactPostRow(pal, rec),
                          if (rec != snap.recentPosts.take(4).last)
                            Divider(height: 16, color: c.divider),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKpiCard(_KpiCardData k) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: c.cardSurface,
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: InkWell(
        onTap: k.onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: k.color.withValues(alpha: isDark ? 0.30 : 0.20),
              width: 1.15,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                k.color.withValues(alpha: isDark ? 0.12 : 0.06),
                c.cardSurface,
              ],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: k.color.withValues(alpha: isDark ? 0.22 : 0.14),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(k.icon, color: k.color, size: 19),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: k.color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        k.pill,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: k.color,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                k.value,
                style: context.text.headlineMedium?.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  fontSize: 26,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                k.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLiveVisitorsPanel(
    _AdminPalette pal,
    List<AdminMemberRecord> visitors,
  ) {
    final c = context.colors;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: pal.live,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: pal.live.withValues(alpha: 0.5),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  context.t('admin.hub_live_visitors_title', {
                    'count': '${visitors.length}',
                  }),
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _section = 1;
                  _memberFilter = 'online';
                }),
                child: Text(context.t('admin.hub_see_all')),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (visitors.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.subtleSurface,
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
              child: Row(
                children: [
                  Icon(Icons.sensors_off_rounded, color: c.textDisabled),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.t('admin.hub_live_visitors_empty'),
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (final v in visitors) ...[
                    Material(
                      color: c.subtleSurface,
                      borderRadius: BorderRadius.circular(AppRadius.card),
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PublicProfilePage(
                              userId: v.id,
                              initialName: v.username,
                            ),
                          ),
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        child: Container(
                          width: 210,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            border: Border.all(
                              color: pal.live.withValues(alpha: 0.30),
                            ),
                          ),
                          child: Row(
                            children: [
                              Stack(
                                children: [
                                  UserAvatar(
                                    name: v.username,
                                    avatarUrl: v.avatarUrl,
                                    radius: 20,
                                  ),
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 11,
                                      height: 11,
                                      decoration: BoxDecoration(
                                        color: pal.live,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: c.subtleSurface,
                                          width: 2,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      v.username,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.titleSmall?.copyWith(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _roleLabel(context, v.role),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: _roleColor(pal, v.role),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _formatOnlineDuration(
                                        context,
                                        PresenceService.instance.onlineSince(
                                          v.id,
                                        ),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.text.bodySmall?.copyWith(
                                        fontSize: 10.5,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActivityChartCard(
    _AdminPalette pal,
    AdminDashboardSnapshot snap,
  ) {
    final c = context.colors;
    final pts = snap.dailyActivity7d;
    int maxVal = 1;
    for (final p in pts) {
      maxVal = math.max(maxVal, math.max(p.newUsers, p.newPosts));
    }
    const maxBarHeight = 110.0;

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.trending_up_rounded, size: 19, color: pal.indigo),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.t('admin.hub_chart_title'),
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            children: [
              _legendDot(pal.indigo, context.t('admin.hub_chart_users')),
              _legendDot(pal.violet, context.t('admin.hub_chart_posts')),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: maxBarHeight + 38,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final p in pts)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _chartBar(
                              height: p.newUsers == 0
                                  ? 4
                                  : (p.newUsers / maxVal) * maxBarHeight,
                              color: pal.indigo,
                            ),
                            const SizedBox(width: 3),
                            _chartBar(
                              height: p.newPosts == 0
                                  ? 4
                                  : (p.newPosts / maxVal) * maxBarHeight,
                              color: pal.violet,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${p.date.day}/${p.date.month}',
                          style: context.text.labelSmall?.copyWith(
                            fontSize: 10,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartBar({required double height, required Color color}) {
    return AnimatedContainer(
      duration: AppDurations.slow,
      curve: Curves.easeOutCubic,
      width: 10,
      height: height.clamp(4.0, 110.0),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: context.text.bodySmall),
      ],
    );
  }

  Widget _buildDistributionCard(
    _AdminPalette pal,
    AdminDashboardSnapshot snap,
  ) {
    final total = math.max(1, snap.totalUsers);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pie_chart_rounded, size: 19, color: pal.cyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.t('admin.hub_distribution_title'),
                  style: context.text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _distBar(
            label: context.t('admin.hub_role_student'),
            count: snap.studentsCount,
            total: total,
            color: pal.indigo,
          ),
          const SizedBox(height: 9),
          _distBar(
            label: context.t('admin.hub_role_teacher'),
            count: snap.teachersCount,
            total: total,
            color: pal.amber,
          ),
          const SizedBox(height: 9),
          _distBar(
            label: context.t('auth.level_secondary'),
            count: snap.levelCounts['secondaire'] ?? 0,
            total: total,
            color: pal.cyan,
          ),
          const SizedBox(height: 9),
          _distBar(
            label: context.t('auth.level_higher'),
            count: snap.levelCounts['superieur'] ?? 0,
            total: total,
            color: pal.violet,
          ),
          const SizedBox(height: 9),
          _distBar(
            label: 'FR / EN',
            count: snap.languageCounts['fr'] ?? 0,
            total: total,
            color: pal.live,
            customValue:
                '${snap.languageCounts['fr'] ?? 0} FR · ${snap.languageCounts['en'] ?? 0} EN',
          ),
        ],
      ),
    );
  }

  Widget _distBar({
    required String label,
    required int count,
    required int total,
    required Color color,
    String? customValue,
  }) {
    final c = context.colors;
    final ratio = (count / math.max(1, total)).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: context.text.bodySmall?.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              customValue ?? '$count (${(ratio * 100).round()}%)',
              style: context.text.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 6,
            backgroundColor: c.subtleSurface,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactPostRow(_AdminPalette pal, AdminPostRecord rec) {
    final c = context.colors;
    final p = rec.post;
    final typeColor = _postTypeColor(pal, p.postType);
    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => PostDetailPage(post: p)),
      ),
      borderRadius: BorderRadius.circular(AppRadius.chip),
      child: Row(
        children: [
          UserAvatar(
            name: p.authorName,
            avatarUrl: p.authorAvatarUrl,
            radius: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (p.title != null && p.title!.trim().isNotEmpty)
                      ? p.title!
                      : p.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${p.authorName} • ${_formatShortDate(p.createdAt)} • ${p.reactionsCount}♥ ${p.commentsCount}💬',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (rec.reportCount > 0 ? pal.rose : typeColor).withValues(
                alpha: 0.14,
              ),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              rec.reportCount > 0
                  ? '⚑ ${rec.reportCount}'
                  : _postTypeLabel(context, p.postType),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: rec.reportCount > 0 ? pal.rose : typeColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── SECTION 1 : VISITEURS & MEMBRES ────────────────────────────────────────

  Widget _buildMembersSection(
    _AdminPalette pal,
    AdminDashboardSnapshot snap,
    Set<String> onlineIds,
  ) {
    final hPad = context.isDesktop ? AppSpacing.lg : AppSpacing.md;
    final query = _memberQuery.trim().toLowerCase();

    final byId = <String, AdminMemberRecord>{
      for (final m in snap.members) m.id: m,
      ..._extraOnlineProfiles,
    };
    final allMembers = byId.values.toList()
      ..sort((a, b) {
        final ao = onlineIds.contains(a.id) ? 0 : 1;
        final bo = onlineIds.contains(b.id) ? 0 : 1;
        if (ao != bo) return ao.compareTo(bo);
        return b.createdAt.compareTo(a.createdAt);
      });

    final filtered = allMembers.where((m) {
      if (_memberFilter == 'online' && !onlineIds.contains(m.id)) return false;
      if (_memberFilter != 'all' &&
          _memberFilter != 'online' &&
          m.role != _memberFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return m.username.toLowerCase().contains(query) ||
          (m.phone ?? '').toLowerCase().contains(query) ||
          (m.schoolLevel ?? '').toLowerCase().contains(query) ||
          m.role.toLowerCase().contains(query);
    }).toList();

    final c = context.colors;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 8),
              child: TextField(
                controller: _memberSearchCtrl,
                onChanged: (v) => setState(() => _memberQuery = v),
                decoration: InputDecoration(
                  hintText: context.t('admin.hub_members_search'),
                  prefixIcon: Icon(Icons.search_rounded, color: pal.indigo),
                  suffixIcon: _memberQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _memberSearchCtrl.clear();
                            setState(() => _memberQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: c.cardSurface,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: c.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: c.border),
                  ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 4),
              child: Row(
                children: [
                  _filterChip(
                    'all',
                    '${context.t('admin.hub_filter_all')} (${allMembers.length})',
                    pal.indigo,
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    'online',
                    '${context.t('admin.hub_filter_online')} (${onlineIds.length})',
                    pal.live,
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    'teacher',
                    '${context.t('admin.hub_role_teacher')} (${snap.teachersCount})',
                    pal.amber,
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    'student',
                    '${context.t('admin.hub_role_student')} (${snap.studentsCount})',
                    pal.cyan,
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    'admin',
                    '${context.t('admin.hub_role_admin')} (${snap.adminsCount})',
                    pal.violet,
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? AppEmptyState(
                      icon: Icons.person_search_rounded,
                      title: context.t('admin.hub_members_empty'),
                      subtitle: '',
                    )
                  : RefreshIndicator(
                      color: pal.live,
                      onRefresh: () => _loadSnapshot(forceRefresh: true),
                      child: ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          AppSpacing.sm,
                          hPad,
                          96,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _buildMemberCard(
                          pal,
                          filtered[i],
                          onlineIds.contains(filtered[i].id),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberCard(
    _AdminPalette pal,
    AdminMemberRecord m,
    bool isOnline,
  ) {
    final c = context.colors;
    final rColor = _roleColor(pal, m.role);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  UserAvatar(
                    name: m.username,
                    avatarUrl: m.avatarUrl,
                    radius: 22,
                  ),
                  if (isOnline)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: pal.live,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.cardSurface, width: 2),
                        ),
                      ),
                    ),
                ],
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
                            m.username,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (m.isVerified) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: pal.cyan,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _smallTag(_roleLabel(context, m.role), rColor),
                        _smallTag(
                          _levelLabel(context, m.schoolLevel),
                          c.textSecondary,
                        ),
                        if (m.preferredLanguage != null &&
                            m.preferredLanguage!.isNotEmpty)
                          _smallTag(
                            m.preferredLanguage!.toUpperCase(),
                            pal.indigo,
                          ),
                        if (isOnline)
                          _smallTag(
                            _formatOnlineDuration(
                              context,
                              PresenceService.instance.onlineSince(m.id),
                            ),
                            pal.live,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${context.t('admin.hub_joined')} ${_formatShortDate(m.createdAt)}',
                style: context.text.bodySmall?.copyWith(color: c.textSecondary),
              ),
              if (m.phone != null && m.phone!.isNotEmpty)
                Text(
                  m.phone!,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              if (m.aiTokensToday > 0 || m.aiCoursesToday > 0)
                _smallTag(
                  'IA: ${m.aiTokensToday} tok · ${m.aiCoursesToday} cours',
                  pal.violet,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PublicProfilePage(
                      userId: m.id,
                      initialName: m.username,
                    ),
                  ),
                ),
                icon: const Icon(Icons.person_outline_rounded, size: 16),
                label: Text(context.t('admin.hub_view_profile')),
              ),
              if (m.role == 'student')
                FilledButton.tonalIcon(
                  onPressed: () => _confirmPromoteTeacher(m),
                  icon: Icon(Icons.verified_rounded, size: 16, color: pal.amber),
                  label: Text(context.t('admin.hub_promote_action')),
                ),
              if (m.role == 'teacher')
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: pal.rose,
                    side: BorderSide(color: pal.rose.withValues(alpha: 0.4)),
                  ),
                  onPressed: () => _confirmRevokeTeacher(m),
                  icon: const Icon(Icons.person_off_rounded, size: 16),
                  label: Text(context.t('social_chat.revoke_teacher_action')),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ── SECTION 2 : SUPERVISION DES PUBLICATIONS ───────────────────────────────

  Widget _buildPostsSection(
    _AdminPalette pal,
    AdminDashboardSnapshot snap,
    Set<String> onlineIds,
  ) {
    final c = context.colors;
    final hPad = context.isDesktop ? AppSpacing.lg : AppSpacing.md;
    final query = _postQuery.trim().toLowerCase();

    final filtered = snap.recentPosts.where((rec) {
      final p = rec.post;
      if (_postFilter == 'flagged' && rec.reportCount == 0) return false;
      if (_postFilter != 'all' &&
          _postFilter != 'flagged' &&
          p.postType.value != _postFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return (p.title ?? '').toLowerCase().contains(query) ||
          p.body.toLowerCase().contains(query) ||
          p.authorName.toLowerCase().contains(query);
    }).toList();

    final flaggedCount = snap.recentPosts
        .where((r) => r.reportCount > 0)
        .length;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 8),
              child: TextField(
                controller: _postSearchCtrl,
                onChanged: (v) => setState(() => _postQuery = v),
                decoration: InputDecoration(
                  hintText: context.t('admin.hub_posts_search'),
                  prefixIcon: Icon(Icons.search_rounded, color: pal.violet),
                  suffixIcon: _postQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () {
                            _postSearchCtrl.clear();
                            setState(() => _postQuery = '');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: c.cardSurface,
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: c.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    borderSide: BorderSide(color: c.border),
                  ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 4),
              child: Row(
                children: [
                  _filterChip(
                    'all',
                    '${context.t('admin.hub_filter_all')} (${snap.recentPosts.length})',
                    pal.violet,
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    'flagged',
                    '${context.t('admin.hub_post_filter_flagged')} ($flaggedCount)',
                    pal.rose,
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    'question',
                    context.t('admin.hub_post_filter_questions'),
                    pal.amber,
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    'discovery',
                    context.t('admin.hub_post_filter_discoveries'),
                    pal.indigo,
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    'project_showcase',
                    context.t('admin.hub_post_filter_projects'),
                    pal.cyan,
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    'discussion',
                    context.t('admin.hub_post_filter_discussions'),
                    pal.live,
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? AppEmptyState(
                      icon: Icons.article_outlined,
                      title: context.t('admin.hub_posts_empty'),
                      subtitle: '',
                    )
                  : RefreshIndicator(
                      color: pal.violet,
                      onRefresh: () => _loadSnapshot(forceRefresh: true),
                      child: ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          hPad,
                          AppSpacing.sm,
                          hPad,
                          96,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _buildPostSupervisionCard(
                          pal,
                          filtered[i],
                          onlineIds.contains(filtered[i].post.authorId),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostSupervisionCard(
    _AdminPalette pal,
    AdminPostRecord rec,
    bool authorOnline,
  ) {
    final c = context.colors;
    final p = rec.post;
    final tColor = _postTypeColor(pal, p.postType);
    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  UserAvatar(
                    name: p.authorName,
                    avatarUrl: p.authorAvatarUrl,
                    radius: 19,
                  ),
                  if (authorOnline)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: pal.live,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.cardSurface, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.authorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _formatShortDate(p.createdAt),
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                children: [
                  _smallTag(_postTypeLabel(context, p.postType), tColor),
                  if (rec.reportCount > 0)
                    _smallTag('⚑ ${rec.reportCount}', pal.rose),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (p.title != null && p.title!.trim().isNotEmpty) ...[
            Text(
              p.title!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            p.body,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodyMedium?.copyWith(
              color: c.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _smallTag('${p.reactionsCount} ♥', pal.rose),
              const SizedBox(width: 6),
              _smallTag('${p.commentsCount} 💬', pal.indigo),
              if (p.mediaUrls.isNotEmpty) ...[
                const SizedBox(width: 6),
                _smallTag('${p.mediaUrls.length} 🖼', pal.cyan),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PostDetailPage(post: p)),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(context.t('admin.hub_open_post')),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PublicProfilePage(
                      userId: p.authorId,
                      initialName: p.authorName,
                    ),
                  ),
                ),
                icon: const Icon(Icons.person_outline_rounded, size: 16),
                label: Text(context.t('admin.hub_view_author')),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: pal.rose,
                  side: BorderSide(color: pal.rose.withValues(alpha: 0.4)),
                ),
                onPressed: () => _confirmDeletePost(rec),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(context.t('common.delete')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── SECTION 3 : MODÉRATION & ENSEIGNANTS ───────────────────────────────────

  Widget _buildModerationSection(
    _AdminPalette pal,
    AdminDashboardSnapshot? snap,
  ) {
    final hPad = context.isDesktop ? AppSpacing.lg : AppSpacing.md;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Row(
                children: [
                  _subTogglePill(
                    label:
                        '${context.t('admin.hub_mod_reports')} (${snap?.pendingReportsCount ?? 0})',
                    icon: Icons.flag_rounded,
                    color: pal.rose,
                    selected: _modSubTab == 0,
                    onTap: () => setState(() => _modSubTab = 0),
                  ),
                  const SizedBox(width: 8),
                  _subTogglePill(
                    label:
                        '${context.t('admin.hub_mod_teachers')} (${snap?.pendingTeacherRequestsCount ?? 0})',
                    icon: Icons.verified_user_rounded,
                    color: pal.amber,
                    selected: _modSubTab == 1,
                    onTap: () => setState(() => _modSubTab = 1),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: _modSubTab == 0
              ? const AdminReportsPage(embedded: true)
              : const TeacherRequestsAdminPage(embedded: true),
        ),
      ],
    );
  }

  // ── SECTION 4 : ÉCOSYSTÈME, AVIS & VERSIONS ────────────────────────────────

  Widget _buildEcosystemSection(
    _AdminPalette pal,
    AdminDashboardSnapshot? snap,
  ) {
    final hPad = context.isDesktop ? AppSpacing.lg : AppSpacing.md;
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _subTogglePill(
                      label:
                          '${context.t('admin.hub_eco_feedback')} (${snap?.newFeedbackCount ?? 0})',
                      icon: Icons.star_rate_rounded,
                      color: pal.amber,
                      selected: _ecoSubTab == 0,
                      onTap: () => setState(() => _ecoSubTab = 0),
                    ),
                    const SizedBox(width: 8),
                    _subTogglePill(
                      label: context.t('admin.hub_eco_media'),
                      icon: Icons.newspaper_rounded,
                      color: pal.cyan,
                      selected: _ecoSubTab == 1,
                      onTap: () => setState(() => _ecoSubTab = 1),
                    ),
                    const SizedBox(width: 8),
                    _subTogglePill(
                      label:
                          '${context.t('admin.hub_eco_releases')} (${snap?.releases.length ?? 0})',
                      icon: Icons.system_update_rounded,
                      color: pal.indigo,
                      selected: _ecoSubTab == 2,
                      onTap: () => setState(() => _ecoSubTab = 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: switch (_ecoSubTab) {
            0 => const AppFeedbackAdminPage(embedded: true),
            1 => const MediaSourcesAdminPage(embedded: true),
            _ => _buildReleasesView(pal, snap?.releases ?? const []),
          },
        ),
      ],
    );
  }

  Widget _buildReleasesView(
    _AdminPalette pal,
    List<AdminReleaseRecord> releases,
  ) {
    final c = context.colors;
    final hPad = context.isDesktop ? AppSpacing.lg : AppSpacing.md;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 6),
              child: Row(
                children: [
                  Text(
                    context.t('admin.hub_eco_releases'),
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () => _openReleaseDialog(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(context.t('admin.hub_release_new_btn')),
                  ),
                ],
              ),
            ),
            Expanded(
              child: releases.isEmpty
                  ? AppEmptyState(
                      icon: Icons.system_update_outlined,
                      title: context.t('admin.hub_releases_empty'),
                      subtitle: '',
                    )
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 96),
                      itemCount: releases.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final r = releases[i];
                        return AppCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _smallTag(
                                    'v${r.versionName} · #${r.versionCode}',
                                    pal.indigo,
                                  ),
                                  const SizedBox(width: 6),
                                  _smallTag(
                                    r.isPublished
                                        ? context.t('admin.hub_release_published')
                                        : context.t('admin.hub_release_draft'),
                                    r.isPublished ? pal.live : c.textSecondary,
                                  ),
                                  if (r.forceUpdate) ...[
                                    const SizedBox(width: 6),
                                    _smallTag(
                                      context.t('admin.hub_release_forced_tag'),
                                      pal.rose,
                                    ),
                                  ],
                                  const Spacer(),
                                  Switch(
                                    value: r.isPublished,
                                    onChanged: (v) async {
                                      await AdminDashboardService
                                          .toggleReleasePublished(r.id, v);
                                      await _loadSnapshot(forceRefresh: true);
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                r.title,
                                style: context.text.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (r.notes.trim().isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  r.notes,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.text.bodySmall?.copyWith(
                                    color: c.textSecondary,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  TextButton.icon(
                                    onPressed: () =>
                                        _openReleaseDialog(existing: r),
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 16,
                                    ),
                                    label: Text(context.t('common.edit')),
                                  ),
                                  const SizedBox(width: 6),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      foregroundColor: pal.rose,
                                    ),
                                    onPressed: () => _confirmDeleteRelease(r),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 16,
                                    ),
                                    label: Text(context.t('common.delete')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Helpers UI ─────────────────────────────────────────────────────────────

  Widget _filterChip(
    String value,
    String label,
    Color color,
    String current,
    ValueChanged<String> onSelect,
  ) {
    final c = context.colors;
    final selected = current == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? color.withValues(alpha: 0.16) : c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: () => onSelect(value),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected ? color : c.border,
                width: selected ? 1.4 : 1.0,
              ),
            ),
            child: Text(
              label,
              style: context.text.labelSmall?.copyWith(
                color: selected ? color : c.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _subTogglePill({
    required String label,
    required IconData icon,
    required Color color,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return Material(
      color: selected ? color.withValues(alpha: 0.16) : c.cardSurface,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? color : c.border,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: selected ? color : c.textSecondary),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelSmall?.copyWith(
                  color: selected ? color : c.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _smallTag(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(AppRadius.pill),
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
}

class _KpiCardData {
  final String title;
  final String value;
  final String pill;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _KpiCardData({
    required this.title,
    required this.value,
    required this.pill,
    required this.icon,
    required this.color,
    required this.onTap,
  });
}
