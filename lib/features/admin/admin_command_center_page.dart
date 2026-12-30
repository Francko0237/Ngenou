import 'dart:async';
import 'dart:math' as math;

import 'package:go_router/go_router.dart';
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
import 'subject_requests_admin_page.dart';
import 'teacher_requests_admin_page.dart';

/// Console d'administration Ngenou — palette sobre & cohérente avec le thème actif.
/// - Couleur de marque unique (`c.primary` / `c.primaryContainer`) sur la structure
///   (navigation, filtres, graphiques, actions principales).
/// - Couleurs sémantiques (`c.success`, `c.warning`, `c.error`) réservées
///   strictement aux états réels (en ligne, en attente, signalé / suppression).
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
  int _modSubTab = 0; // 0=Reports, 1=Teachers, 2=Subjects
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
  String _postFilter = 'all';

  late final AnimationController _pulseCtrl;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection.clamp(0, 4);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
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
    'parent' => context.t('settings.role_parent'),
    _ => context.t('admin.hub_role_student'),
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
    final windowsUrlCtrl = TextEditingController(
      text: existing?.windowsUrl ?? '',
    );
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
                  const SizedBox(height: 10),
                  TextField(
                    controller: windowsUrlCtrl,
                    decoration: InputDecoration(
                      labelText: ctx.tRead('admin.hub_release_windows_label'),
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
    final windowsUrl = windowsUrlCtrl.text.trim();
    versionNameCtrl.dispose();
    versionCodeCtrl.dispose();
    titleCtrl.dispose();
    notesCtrl.dispose();
    apkUrlCtrl.dispose();
    windowsUrlCtrl.dispose();

    if (saved != true || !mounted) return;
    try {
      await AdminDashboardService.createOrUpdateRelease(
        id: existing?.id,
        versionCode: vCode,
        versionName: vName,
        title: title,
        notes: notes,
        apkUrl: apkUrl,
        windowsUrl: windowsUrl,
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
    final presence = context.watch<PresenceService>();
    final onlineIds = presence.onlineUserIds;
    if (onlineIds.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _hydrateMissingOnlineProfiles(onlineIds);
      });
    }
    final onlineVisitors = _resolveOnlineVisitors(onlineIds);
    final snap = _snapshot;
    const maxWidth = 1140.0;

    final body = Column(
      children: [
        // ── En-tête sobre + Bandeau d'état + Navigation unifiée ──────────────
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxWidth),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                context.isDesktop ? AppSpacing.lg : AppSpacing.md,
                AppSpacing.sm + 4,
                context.isDesktop ? AppSpacing.lg : AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildExecutiveHeader(c, onlineVisitors.length),
                  if (snap != null) ...[
                    const SizedBox(height: 10),
                    _buildUrgentStrip(c, snap),
                  ],
                  const SizedBox(height: 12),
                  _buildWorkspaceBar(c, onlineVisitors.length, snap),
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
                  0 => _buildCockpitSection(c, snap!, onlineVisitors),
                  1 => _buildMembersSection(c, snap!, onlineIds),
                  2 => _buildPostsSection(c, snap!, onlineIds),
                  3 => _buildModerationSection(c, snap),
                  _ => _buildEcosystemSection(c, snap),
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

  Widget _buildExecutiveHeader(AppColorTokens c, int liveCount) {
    final isWide = context.screenWidth >= 700;
    return AppCard(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 20 : 14,
        vertical: isWide ? 16 : 13,
      ),
      child: Row(
        children: [
          if (!widget.embedded && Navigator.of(context).canPop()) ...[
            InkWell(
              onTap: () => Navigator.of(context).pop(),
              borderRadius: BorderRadius.circular(AppRadius.chip),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.subtleSurface,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(color: c.border),
                ),
                child: Icon(
                  Icons.arrow_back_rounded,
                  color: c.textPrimary,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(
              Icons.admin_panel_settings_rounded,
              color: c.primary,
              size: 23,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      context.t('admin.hub_title'),
                      style: context.text.titleLarge?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.2,
                      ),
                    ),
                    // Pastille temps réel discrète et professionnelle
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
                          color: c.success.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          border: Border.all(
                            color: c.success.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: _pulseCtrl,
                              builder: (_, __) => Container(
                                width: 6.5,
                                height: 6.5,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: c.success.withValues(
                                    alpha: 0.65 + _pulseCtrl.value * 0.35,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              context.t('admin.hub_live_badge', {
                                'count': '$liveCount',
                              }),
                              style: context.text.labelSmall?.copyWith(
                                color: c.success,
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
                const SizedBox(height: 2),
                Text(
                  context.t('admin.hub_subtitle'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Tooltip(
            message: context.t('courses.teacher_space'),
            child: InkWell(
              onTap: () => context.push('/enseignant'),
              borderRadius: BorderRadius.circular(AppRadius.chip),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                  border: Border.all(
                    color: c.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Icon(
                  Icons.co_present_rounded,
                  color: c.primary,
                  size: 19,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            onTap: _refreshing ? null : () => _loadSnapshot(forceRefresh: true),
            borderRadius: BorderRadius.circular(AppRadius.chip),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 12 : 9,
                vertical: 9,
              ),
              decoration: BoxDecoration(
                color: c.subtleSurface,
                borderRadius: BorderRadius.circular(AppRadius.chip),
                border: Border.all(color: c.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_refreshing)
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.primary,
                      ),
                    )
                  else
                    Icon(
                      Icons.refresh_rounded,
                      color: c.textPrimary,
                      size: 18,
                    ),
                  if (isWide) ...[
                    const SizedBox(width: 6),
                    Text(
                      context.t('common.refresh'),
                      style: context.text.labelLarge?.copyWith(
                        color: c.textPrimary,
                      ),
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

  Widget _buildUrgentStrip(AppColorTokens c, AdminDashboardSnapshot snap) {
    final alerts = <Widget>[];
    if (snap.pendingReportsCount > 0) {
      alerts.add(
        _alertChip(
          color: c.error,
          icon: Icons.flag_outlined,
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
          color: c.warning,
          icon: Icons.school_outlined,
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
    if (snap.pendingSubjectRequestsCount > 0) {
      alerts.add(
        _alertChip(
          color: c.info,
          icon: Icons.category_outlined,
          label: context.t('subject_req.alert_pending', {
            'count': '${snap.pendingSubjectRequestsCount}',
          }),
          onTap: () => setState(() {
            _section = 3;
            _modSubTab = 2;
          }),
        ),
      );
    }
    if (snap.newFeedbackCount > 0) {
      alerts.add(
        _alertChip(
          color: c.primary,
          icon: Icons.rate_review_outlined,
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
          color: c.cardSurface,
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            Icon(Icons.verified_outlined, size: 16, color: c.success),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.t('admin.hub_all_clear'),
                style: context.text.bodySmall?.copyWith(
                  color: c.textSecondary,
                  fontWeight: FontWeight.w600,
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
    final c = context.colors;
    return Material(
      color: c.cardSurface,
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
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelSmall?.copyWith(
                  color: c.textPrimary,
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
    AppColorTokens c,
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
        badge: 0,
        urgent: false,
      ),
      (
        icon: Icons.groups_2_rounded,
        label: context.t('admin.hub_tab_members'),
        badge: liveCount,
        urgent: false,
      ),
      (
        icon: Icons.dynamic_feed_rounded,
        label: context.t('admin.hub_tab_posts'),
        badge: 0,
        urgent: false,
      ),
      (
        icon: Icons.gavel_rounded,
        label: context.t('admin.hub_tab_moderation'),
        badge: modBadge,
        urgent: modBadge > 0,
      ),
      (
        icon: Icons.layers_rounded,
        label: context.t('admin.hub_tab_ecosystem'),
        badge: ecoBadge,
        urgent: false,
      ),
    ];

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
              color: active ? c.primary : c.cardSurface,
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
                      color: active ? c.primary : c.border,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        t.icon,
                        size: 16,
                        color: active ? c.onPrimary : c.textSecondary,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        t.label,
                        style: context.text.labelLarge?.copyWith(
                          color: active ? c.onPrimary : c.textPrimary,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w600,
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
                                ? c.onPrimary.withValues(alpha: 0.22)
                                : (t.urgent
                                      ? c.error.withValues(alpha: 0.14)
                                      : c.subtleSurface),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Text(
                            '${t.badge}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: active
                                  ? c.onPrimary
                                  : (t.urgent ? c.error : c.textSecondary),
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
    AppColorTokens c,
    AdminDashboardSnapshot snap,
    List<AdminMemberRecord> onlineVisitors,
  ) {
    final hPad = context.isDesktop ? AppSpacing.lg : AppSpacing.md;
    final isWide = context.screenWidth >= 960;

    return RefreshIndicator(
      color: c.primary,
      onRefresh: () => _loadSnapshot(forceRefresh: true),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 96),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1140),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Grille KPI sobre et unifiée ──────────────────────────────
                LayoutBuilder(
                  builder: (_, constraints) {
                    final cols = constraints.maxWidth >= 900 ? 3 : 2;
                    const gap = 12.0;
                    final cardW =
                        (constraints.maxWidth - gap * (cols - 1)) / cols;
                    final kpis = [
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_online'),
                        value: '${onlineVisitors.length}',
                        pill: context.t('admin.hub_kpi_online_pill'),
                        icon: Icons.radar_rounded,
                        iconColor: c.success,
                        onTap: () => setState(() {
                          _section = 1;
                          _memberFilter = 'online';
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_users'),
                        value: '${snap.totalUsers}',
                        pill: '+${snap.newUsers7d} / 7j',
                        icon: Icons.people_alt_outlined,
                        iconColor: c.primary,
                        onTap: () => setState(() {
                          _section = 1;
                          _memberFilter = 'all';
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_posts'),
                        value: '${snap.totalPosts}',
                        pill: '+${snap.newPosts7d} / 7j',
                        icon: Icons.article_outlined,
                        iconColor: c.primary,
                        onTap: () => setState(() => _section = 2),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_reports'),
                        value: '${snap.pendingReportsCount}',
                        pill: '${snap.totalReportsCount} total',
                        icon: Icons.flag_outlined,
                        iconColor: snap.pendingReportsCount > 0
                            ? c.error
                            : c.primary,
                        highlightBorder: snap.pendingReportsCount > 0
                            ? c.error.withValues(alpha: 0.42)
                            : null,
                        onTap: () => setState(() {
                          _section = 3;
                          _modSubTab = 0;
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_teachers'),
                        value: '${snap.teachersCount}',
                        pill: '${snap.pendingTeacherRequestsCount} en attente',
                        icon: Icons.co_present_outlined,
                        iconColor: c.primary,
                        onTap: () => setState(() {
                          _section = 3;
                          _modSubTab = 1;
                        }),
                      ),
                      _KpiCardData(
                        title: context.t('admin.hub_kpi_ecosystem'),
                        value: '${snap.publicCoursesCount}',
                        pill:
                            '${snap.groupsCount} grp · ${snap.averageRating.toStringAsFixed(1)}★',
                        icon: Icons.hub_outlined,
                        iconColor: c.primary,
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
                            child: _buildKpiCard(c, k),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // ── Visiteurs actifs en direct (avec leurs noms) ──────────────
                _buildLiveVisitorsPanel(c, onlineVisitors),
                const SizedBox(height: 16),

                // ── Modules d'administration directe (rapatriés des Paramètres)
                _buildAdminModulesCard(c, snap),
                const SizedBox(height: 16),

                // ── Graphique 7 jours + Répartition ──────────────────────────
                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 6,
                        child: _buildActivityChartCard(c, snap),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 5,
                        child: _buildDistributionCard(c, snap),
                      ),
                    ],
                  )
                else ...[
                  _buildActivityChartCard(c, snap),
                  const SizedBox(height: 14),
                  _buildDistributionCard(c, snap),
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
                            size: 18,
                            color: c.primary,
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
                          _buildCompactPostRow(c, rec),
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

  Widget _buildAdminModulesCard(AppColorTokens c, AdminDashboardSnapshot snap) {
    final rows = [
      (
        icon: Icons.admin_panel_settings_outlined,
        title: context.t('settings.admin_teachers'),
        subtitle: context.t('settings.admin_teachers_sub'),
        badge: snap.pendingTeacherRequestsCount,
        urgent: false,
        onTap: () => setState(() {
          _section = 3;
          _modSubTab = 1;
        }),
      ),
      (
        icon: Icons.flag_outlined,
        title: context.t('admin.reports_tile_title'),
        subtitle: context.t('admin.reports_tile_sub'),
        badge: snap.pendingReportsCount,
        urgent: snap.pendingReportsCount > 0,
        onTap: () => setState(() {
          _section = 3;
          _modSubTab = 0;
        }),
      ),
      (
        icon: Icons.category_outlined,
        title: context.t('subject_req.admin_tab_label'),
        subtitle: context.t('subject_req.admin_module_sub'),
        badge: snap.pendingSubjectRequestsCount,
        urgent: false,
        onTap: () => setState(() {
          _section = 3;
          _modSubTab = 2;
        }),
      ),
      (
        icon: Icons.newspaper_outlined,
        title: context.t('settings.admin_media'),
        subtitle: context.t('settings.admin_media_sub'),
        badge: 0,
        urgent: false,
        onTap: () => setState(() {
          _section = 4;
          _ecoSubTab = 1;
        }),
      ),
      (
        icon: Icons.star_outline_rounded,
        title: context.t('settings.admin_feedback'),
        subtitle: context.t('settings.admin_feedback_sub'),
        badge: snap.newFeedbackCount,
        urgent: false,
        onTap: () => setState(() {
          _section = 4;
          _ecoSubTab = 0;
        }),
      ),
      (
        icon: Icons.system_update_outlined,
        title: context.t('admin.hub_eco_releases'),
        subtitle:
            '${snap.releases.length} version(s) · ${context.t('admin.hub_release_published')}',
        badge: 0,
        urgent: false,
        onTap: () => setState(() {
          _section = 4;
          _ecoSubTab = 2;
        }),
      ),
    ];

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Text(
              context.t('settings.section_admin'),
              style: context.text.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Divider(height: 1, color: c.divider),
          for (int i = 0; i < rows.length; i++) ...[
            InkWell(
              onTap: rows[i].onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: rows[i].urgent
                            ? c.error.withValues(alpha: 0.12)
                            : c.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        rows[i].icon,
                        size: 18,
                        color: rows[i].urgent ? c.error : c.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rows[i].title,
                            style: context.text.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            rows[i].subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (rows[i].badge > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: rows[i].urgent
                              ? c.error.withValues(alpha: 0.14)
                              : c.primaryContainer,
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(
                          '${rows[i].badge}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: rows[i].urgent ? c.error : c.primary,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 19,
                      color: c.textDisabled,
                    ),
                  ],
                ),
              ),
            ),
            if (i < rows.length - 1) Divider(height: 1, color: c.divider),
          ],
        ],
      ),
    );
  }

  Widget _buildKpiCard(AppColorTokens c, _KpiCardData k) {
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
              color: k.highlightBorder ?? c.border,
              width: 1,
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
                      color: k.iconColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(k.icon, color: k.iconColor, size: 19),
                  ),
                  const Spacer(),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: c.subtleSurface,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                      child: Text(
                        k.pill,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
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
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  fontSize: 25,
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
    AppColorTokens c,
    List<AdminMemberRecord> visitors,
  ) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: c.success,
                  shape: BoxShape.circle,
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
                            border: Border.all(color: c.border),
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
                                        color: c.success,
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
                                        color: c.primary,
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

  Widget _buildActivityChartCard(AppColorTokens c, AdminDashboardSnapshot snap) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryBar = c.primary.withValues(alpha: isDark ? 0.38 : 0.28);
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
              Icon(Icons.trending_up_rounded, size: 18, color: c.primary),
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
              _legendDot(c.primary, context.t('admin.hub_chart_users')),
              _legendDot(secondaryBar, context.t('admin.hub_chart_posts')),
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
                              color: c.primary,
                            ),
                            const SizedBox(width: 3),
                            _chartBar(
                              height: p.newPosts == 0
                                  ? 4
                                  : (p.newPosts / maxVal) * maxBarHeight,
                              color: secondaryBar,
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
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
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

  Widget _buildDistributionCard(AppColorTokens c, AdminDashboardSnapshot snap) {
    final total = math.max(1, snap.totalUsers);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pie_chart_outline_rounded, size: 18, color: c.primary),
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
            c: c,
            label: context.t('admin.hub_role_student'),
            count: snap.studentsCount,
            total: total,
          ),
          const SizedBox(height: 9),
          _distBar(
            c: c,
            label: context.t('admin.hub_role_teacher'),
            count: snap.teachersCount,
            total: total,
          ),
          const SizedBox(height: 9),
          _distBar(
            c: c,
            label: context.t('auth.level_secondary'),
            count: snap.levelCounts['secondaire'] ?? 0,
            total: total,
          ),
          const SizedBox(height: 9),
          _distBar(
            c: c,
            label: context.t('auth.level_higher'),
            count: snap.levelCounts['superieur'] ?? 0,
            total: total,
          ),
          const SizedBox(height: 9),
          _distBar(
            c: c,
            label: 'FR / EN',
            count: snap.languageCounts['fr'] ?? 0,
            total: total,
            customValue:
                '${snap.languageCounts['fr'] ?? 0} FR · ${snap.languageCounts['en'] ?? 0} EN',
          ),
        ],
      ),
    );
  }

  Widget _distBar({
    required AppColorTokens c,
    required String label,
    required int count,
    required int total,
    String? customValue,
  }) {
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
                color: c.textSecondary,
                fontWeight: FontWeight.w700,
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
            valueColor: AlwaysStoppedAnimation<Color>(c.primary),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactPostRow(AppColorTokens c, AdminPostRecord rec) {
    final p = rec.post;
    final flagged = rec.reportCount > 0;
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
                  '${p.authorName} · ${_formatShortDate(p.createdAt)} · ${p.reactionsCount}♥ ${p.commentsCount}💬',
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
          _smallTag(
            flagged
                ? '⚑ ${rec.reportCount}'
                : _postTypeLabel(context, p.postType),
            flagged ? c.error : c.textSecondary,
            bgColor: flagged
                ? c.error.withValues(alpha: 0.12)
                : c.subtleSurface,
          ),
        ],
      ),
    );
  }

  // ── SECTION 1 : VISITEURS & MEMBRES ────────────────────────────────────────

  Widget _buildMembersSection(
    AppColorTokens c,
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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1140),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 8),
              child: TextField(
                controller: _memberSearchCtrl,
                onChanged: (v) => setState(() => _memberQuery = v),
                decoration: InputDecoration(
                  hintText: context.t('admin.hub_members_search'),
                  prefixIcon: Icon(Icons.search_rounded, color: c.textSecondary),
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
                    c,
                    'all',
                    '${context.t('admin.hub_filter_all')} (${allMembers.length})',
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    c,
                    'online',
                    '${context.t('admin.hub_filter_online')} (${onlineIds.length})',
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    c,
                    'teacher',
                    '${context.t('admin.hub_role_teacher')} (${snap.teachersCount})',
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    c,
                    'student',
                    '${context.t('admin.hub_role_student')} (${snap.studentsCount})',
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    c,
                    'parent',
                    context.t('settings.role_parent'),
                    _memberFilter,
                    (v) => setState(() => _memberFilter = v),
                  ),
                  _filterChip(
                    c,
                    'admin',
                    '${context.t('admin.hub_role_admin')} (${snap.adminsCount})',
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
                      color: c.primary,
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
                          c,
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
    AppColorTokens c,
    AdminMemberRecord m,
    bool isOnline,
  ) {
    final isElevated = m.role == 'admin' || m.role == 'teacher';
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
                          color: c.success,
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
                            color: c.primary,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        _smallTag(
                          _roleLabel(context, m.role),
                          isElevated ? c.primary : c.textSecondary,
                          bgColor: isElevated
                              ? c.primaryContainer
                              : c.subtleSurface,
                        ),
                        _smallTag(
                          _levelLabel(context, m.schoolLevel),
                          c.textSecondary,
                          bgColor: c.subtleSurface,
                        ),
                        if (m.preferredLanguage != null &&
                            m.preferredLanguage!.isNotEmpty)
                          _smallTag(
                            m.preferredLanguage!.toUpperCase(),
                            c.textSecondary,
                            bgColor: c.subtleSurface,
                          ),
                        if (isOnline)
                          _smallTag(
                            _formatOnlineDuration(
                              context,
                              PresenceService.instance.onlineSince(m.id),
                            ),
                            c.success,
                            bgColor: c.success.withValues(alpha: 0.12),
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
                  c.primary,
                  bgColor: c.primaryContainer,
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
                  icon: Icon(Icons.verified_rounded, size: 16, color: c.primary),
                  label: Text(context.t('admin.hub_promote_action')),
                ),
              if (m.role == 'teacher')
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.error,
                    side: BorderSide(color: c.error.withValues(alpha: 0.4)),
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
    AppColorTokens c,
    AdminDashboardSnapshot snap,
    Set<String> onlineIds,
  ) {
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
        constraints: const BoxConstraints(maxWidth: 1140),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, AppSpacing.sm, hPad, 8),
              child: TextField(
                controller: _postSearchCtrl,
                onChanged: (v) => setState(() => _postQuery = v),
                decoration: InputDecoration(
                  hintText: context.t('admin.hub_posts_search'),
                  prefixIcon: Icon(Icons.search_rounded, color: c.textSecondary),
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
                    c,
                    'all',
                    '${context.t('admin.hub_filter_all')} (${snap.recentPosts.length})',
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    c,
                    'flagged',
                    '${context.t('admin.hub_post_filter_flagged')} ($flaggedCount)',
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                    accentOverride: flaggedCount > 0 ? c.error : null,
                  ),
                  _filterChip(
                    c,
                    'question',
                    context.t('admin.hub_post_filter_questions'),
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    c,
                    'discovery',
                    context.t('admin.hub_post_filter_discoveries'),
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    c,
                    'project_showcase',
                    context.t('admin.hub_post_filter_projects'),
                    _postFilter,
                    (v) => setState(() => _postFilter = v),
                  ),
                  _filterChip(
                    c,
                    'discussion',
                    context.t('admin.hub_post_filter_discussions'),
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
                      color: c.primary,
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
                          c,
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
    AppColorTokens c,
    AdminPostRecord rec,
    bool authorOnline,
  ) {
    final p = rec.post;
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
                          color: c.success,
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
                  _smallTag(
                    _postTypeLabel(context, p.postType),
                    c.textSecondary,
                    bgColor: c.subtleSurface,
                  ),
                  if (rec.reportCount > 0)
                    _smallTag(
                      '⚑ ${rec.reportCount}',
                      c.error,
                      bgColor: c.error.withValues(alpha: 0.12),
                    ),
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
              _smallTag(
                '${p.reactionsCount} ♥',
                c.textSecondary,
                bgColor: c.subtleSurface,
              ),
              const SizedBox(width: 6),
              _smallTag(
                '${p.commentsCount} 💬',
                c.textSecondary,
                bgColor: c.subtleSurface,
              ),
              if (p.mediaUrls.isNotEmpty) ...[
                const SizedBox(width: 6),
                _smallTag(
                  '${p.mediaUrls.length} 🖼',
                  c.textSecondary,
                  bgColor: c.subtleSurface,
                ),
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
                  foregroundColor: c.error,
                  side: BorderSide(color: c.error.withValues(alpha: 0.4)),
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
    AppColorTokens c,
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
                      c: c,
                      label:
                          '${context.t('admin.hub_mod_reports')} (${snap?.pendingReportsCount ?? 0})',
                      icon: Icons.flag_outlined,
                      selected: _modSubTab == 0,
                      onTap: () => setState(() => _modSubTab = 0),
                    ),
                    const SizedBox(width: 8),
                    _subTogglePill(
                      c: c,
                      label:
                          '${context.t('admin.hub_mod_teachers')} (${snap?.pendingTeacherRequestsCount ?? 0})',
                      icon: Icons.verified_user_outlined,
                      selected: _modSubTab == 1,
                      onTap: () => setState(() => _modSubTab = 1),
                    ),
                    const SizedBox(width: 8),
                    _subTogglePill(
                      c: c,
                      label:
                          '${context.t('subject_req.admin_tab_label')} (${snap?.pendingSubjectRequestsCount ?? 0})',
                      icon: Icons.category_outlined,
                      selected: _modSubTab == 2,
                      onTap: () => setState(() => _modSubTab = 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: switch (_modSubTab) {
            0 => const AdminReportsPage(embedded: true),
            1 => const TeacherRequestsAdminPage(embedded: true),
            _ => const SubjectRequestsAdminPage(embedded: true),
          },
        ),
      ],
    );
  }

  // ── SECTION 4 : ÉCOSYSTÈME, AVIS & VERSIONS ────────────────────────────────

  Widget _buildEcosystemSection(
    AppColorTokens c,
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
                      c: c,
                      label:
                          '${context.t('admin.hub_eco_feedback')} (${snap?.newFeedbackCount ?? 0})',
                      icon: Icons.star_outline_rounded,
                      selected: _ecoSubTab == 0,
                      onTap: () => setState(() => _ecoSubTab = 0),
                    ),
                    const SizedBox(width: 8),
                    _subTogglePill(
                      c: c,
                      label: context.t('admin.hub_eco_media'),
                      icon: Icons.newspaper_outlined,
                      selected: _ecoSubTab == 1,
                      onTap: () => setState(() => _ecoSubTab = 1),
                    ),
                    const SizedBox(width: 8),
                    _subTogglePill(
                      c: c,
                      label:
                          '${context.t('admin.hub_eco_releases')} (${snap?.releases.length ?? 0})',
                      icon: Icons.system_update_outlined,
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
            _ => _buildReleasesView(c, snap?.releases ?? const []),
          },
        ),
      ],
    );
  }

  Widget _buildReleasesView(
    AppColorTokens c,
    List<AdminReleaseRecord> releases,
  ) {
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
                                    c.primary,
                                    bgColor: c.primaryContainer,
                                  ),
                                  const SizedBox(width: 6),
                                  _smallTag(
                                    r.isPublished
                                        ? context.t('admin.hub_release_published')
                                        : context.t('admin.hub_release_draft'),
                                    r.isPublished ? c.success : c.textSecondary,
                                    bgColor: r.isPublished
                                        ? c.success.withValues(alpha: 0.12)
                                        : c.subtleSurface,
                                  ),
                                  if (r.forceUpdate) ...[
                                    const SizedBox(width: 6),
                                    _smallTag(
                                      context.t('admin.hub_release_forced_tag'),
                                      c.error,
                                      bgColor: c.error.withValues(alpha: 0.12),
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
                                      foregroundColor: c.error,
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
    AppColorTokens c,
    String value,
    String label,
    String current,
    ValueChanged<String> onSelect, {
    Color? accentOverride,
  }) {
    final selected = current == value;
    final activeColor = accentOverride ?? c.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected
            ? activeColor.withValues(alpha: 0.14)
            : c.cardSurface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: () => onSelect(value),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected ? activeColor : c.border,
                width: selected ? 1.2 : 1.0,
              ),
            ),
            child: Text(
              label,
              style: context.text.labelSmall?.copyWith(
                color: selected ? activeColor : c.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _subTogglePill({
    required AppColorTokens c,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? c.primaryContainer : c.cardSurface,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(
              color: selected ? c.primary : c.border,
              width: selected ? 1.2 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? c.primary : c.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: context.text.labelSmall?.copyWith(
                  color: selected ? c.primary : c.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _smallTag(String label, Color fgColor, {required Color bgColor}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fgColor,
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
  final Color iconColor;
  final Color? highlightBorder;
  final VoidCallback onTap;

  const _KpiCardData({
    required this.title,
    required this.value,
    required this.pill,
    required this.icon,
    required this.iconColor,
    this.highlightBorder,
    required this.onTap,
  });
}
