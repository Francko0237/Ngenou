import 'dart:async';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/course_share_service.dart';
import '../../core/services/sync_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import 'course_studio_page.dart';

/// Boîte de réception & historique des cours partagés en interne
/// (Élève ↔ Élève et Élève → Enseignant).
/// Un cours reçu doit être téléchargé avant d'être ouvert dans l'interface
/// de cours habituelle (avec ses statistiques initialisées immédiatement à 0 %).
class SharedCoursesInboxPage extends StatefulWidget {
  const SharedCoursesInboxPage({super.key});

  @override
  State<SharedCoursesInboxPage> createState() => _SharedCoursesInboxPageState();
}

class _SharedCoursesInboxPageState extends State<SharedCoursesInboxPage> {
  int _tab = 0; // 0 = Reçus, 1 = Envoyés
  bool _loading = true;
  String _role = 'student';
  List<SharedCourseRecord> _received = const [];
  List<SharedCourseRecord> _sent = const [];
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        AuthService.getUserRole(),
        CourseShareService.fetchReceivedCourses(),
        CourseShareService.fetchSentCourses(),
      ]);
      if (!mounted) return;
      setState(() {
        _role = results[0] as String;
        _received = results[1] as List<SharedCourseRecord>;
        _sent = results[2] as List<SharedCourseRecord>;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<String?> _importCourse(SharedCourseRecord record) async {
    setState(() => _busyId = record.id);
    try {
      final customProvider = context.read<CustomCoursesProvider>();
      final progressionProvider = context.read<ProgressionProvider>();
      final existingIds =
          customProvider.modules.map((m) => m.matiere.id).toSet();
      final pkg = CourseShareService.prepareImportablePackage(
        record,
        existingMatiereIds: existingIds,
      );
      final err = await customProvider.importCourse(pkg);
      if (err != null) {
        if (mounted) showUserErrorSnackBar(context, Exception(err));
        return null;
      }
      // Initialise immédiatement les stats à 0 % (sans attendre le cycle de sync).
      await progressionProvider.resetProgression(pkg.matiere.id);
      await CourseShareService.updateStatus(record.id, 'imported');
      unawaited(SyncService.instance.syncAll());

      if (mounted) {
        setState(() {
          _received = _received
              .map(
                (r) => r.id == record.id ? r.copyWith(status: 'imported') : r,
              )
              .toList();
          _busyId = null;
        });
        final c = context.colors;
        final messenger = ScaffoldMessenger.of(context);
        messenger.clearSnackBars();
        messenger.showSnackBar(
          SnackBar(
            backgroundColor: c.success,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.chip),
            ),
            content: Text(
              context.tRead('share_course.imported_toast', {
                'title': record.courseTitle,
              }),
            ),
            action: SnackBarAction(
              label: context.tRead('share_course.open_course_btn'),
              textColor: c.onPrimary,
              onPressed: () {
                if (mounted) context.push('/cours/${pkg.matiere.id}');
              },
            ),
          ),
        );
      }
      return pkg.matiere.id;
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showUserErrorSnackBar(context, e);
      }
      return null;
    }
  }

  Future<void> _openInStudio(SharedCourseRecord record) async {
    final existingIds = context
        .read<CustomCoursesProvider>()
        .modules
        .map((m) => m.matiere.id)
        .toSet();
    final alreadyInstalledId = CourseShareService.resolveInstalledMatiereId(
      record,
      existingIds,
    );
    final targetId = alreadyInstalledId ?? await _importCourse(record);
    if (targetId == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CourseStudioPage(matiereId: targetId),
        fullscreenDialog: true,
      ),
    );
  }

  Future<void> _decline(SharedCourseRecord record) async {
    setState(() => _busyId = record.id);
    try {
      await CourseShareService.updateStatus(record.id, 'declined');
      if (mounted) {
        setState(() {
          _received = _received
              .map(
                (r) => r.id == record.id ? r.copyWith(status: 'declined') : r,
              )
              .toList();
          _busyId = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  Future<void> _deleteRecord(
    SharedCourseRecord record, {
    required bool isSent,
  }) async {
    setState(() => _busyId = record.id);
    try {
      await CourseShareService.deleteShare(record.id);
      if (mounted) {
        setState(() {
          if (isSent) {
            _sent = _sent.where((r) => r.id != record.id).toList();
          } else {
            _received = _received.where((r) => r.id != record.id).toList();
          }
          _busyId = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busyId = null);
        showUserErrorSnackBar(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final canOpenStudio = _role == 'teacher' || _role == 'admin';
    final pendingCount = _received.where((r) => r.status == 'pending').length;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          context.t('share_course.inbox_title'),
          style: context.text.titleLarge,
        ),
        actions: [
          IconButton(
            tooltip: context.t('common.refresh'),
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: context.isDesktop ? 920 : AppBreakpoints.feedMaxWidth,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: AppTabBar(
                  labels: [
                    pendingCount > 0
                        ? '${context.t('share_course.tab_received')} ($pendingCount)'
                        : context.t('share_course.tab_received'),
                    context.t('share_course.tab_sent'),
                  ],
                  selectedIndex: _tab,
                  onChanged: (idx) => setState(() => _tab = idx),
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: _tab == 0
                            ? _buildReceivedList(context, canOpenStudio)
                            : _buildSentList(context),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReceivedList(BuildContext context, bool canOpenStudio) {
    if (_received.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 60),
          AppEmptyState(
            icon: Icons.move_to_inbox_outlined,
            title: context.t('share_course.empty_received_title'),
            subtitle: context.t('share_course.empty_received_sub'),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _received.length,
      itemBuilder: (context, idx) {
        final r = _received[idx];
        final isBusy = _busyId == r.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildShareCard(
            context,
            r,
            isSent: false,
            isBusy: isBusy,
            canOpenStudio: canOpenStudio,
          ),
        );
      },
    );
  }

  Widget _buildSentList(BuildContext context) {
    if (_sent.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 60),
          AppEmptyState(
            icon: Icons.outbox_outlined,
            title: context.t('share_course.empty_sent_title'),
            subtitle: context.t('share_course.empty_sent_sub'),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _sent.length,
      itemBuilder: (context, idx) {
        final r = _sent[idx];
        final isBusy = _busyId == r.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildShareCard(
            context,
            r,
            isSent: true,
            isBusy: isBusy,
            canOpenStudio: false,
          ),
        );
      },
    );
  }

  Widget _buildShareCard(
    BuildContext context,
    SharedCourseRecord r, {
    required bool isSent,
    required bool isBusy,
    required bool canOpenStudio,
  }) {
    final c = context.colors;
    final installedIds = context
        .watch<CustomCoursesProvider>()
        .modules
        .map((m) => m.matiere.id)
        .toSet();
    final installedId = isSent
        ? (installedIds.contains(r.sourceMatiereId)
              ? r.sourceMatiereId
              : null)
        : CourseShareService.resolveInstalledMatiereId(r, installedIds);

    final statusColor = switch (r.status) {
      'imported' => c.success,
      'declined' => c.error,
      _ => c.warning,
    };
    final statusLabel = switch (r.status) {
      'imported' => context.t('share_course.status_imported'),
      'declined' => context.t('share_course.status_declined'),
      _ => context.t('share_course.status_pending'),
    };

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                name: r.otherName,
                avatarUrl: r.otherAvatarUrl,
                radius: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            isSent
                                ? context.t('share_course.to_person', {
                                    'name': r.otherName,
                                  })
                                : context.t('share_course.from_person', {
                                    'name': r.otherName,
                                  }),
                            style: context.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (r.otherVerified) ...[
                          const SizedBox(width: 4),
                          Icon(Icons.verified_rounded, size: 14, color: c.info),
                        ],
                      ],
                    ),
                    Text(
                      r.courseTitle,
                      style: context.text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: context.text.labelSmall?.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (r.courseDescription.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              r.courseDescription,
              style: context.text.bodySmall?.copyWith(color: c.textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (r.note != null && r.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.subtleSurface,
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              child: Text(
                '« ${r.note!} »',
                style: context.text.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
          if (!isSent && installedId == null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.download_for_offline_outlined,
                  size: 14,
                  color: c.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    context.t('share_course.download_required_hint'),
                    style: context.text.bodySmall?.copyWith(
                      color: c.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (isSent) ...[
                if (installedId != null)
                  OutlinedButton.icon(
                    onPressed: isBusy
                        ? null
                        : () => context.push('/cours/$installedId'),
                    icon: const Icon(Icons.menu_book_rounded, size: 16),
                    label: Text(context.t('share_course.open_course_btn')),
                  ),
              ] else if (installedId == null) ...[
                FilledButton.icon(
                  onPressed: isBusy ? null : () => _importCourse(r),
                  icon: isBusy
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_rounded, size: 16),
                  label: Text(context.t('share_course.import_btn')),
                ),
                if (canOpenStudio)
                  FilledButton.tonalIcon(
                    onPressed: isBusy ? null : () => _openInStudio(r),
                    icon: const Icon(Icons.edit_note_rounded, size: 16),
                    label: Text(context.t('share_course.open_studio_btn')),
                  ),
                if (r.status == 'pending')
                  TextButton(
                    onPressed: isBusy ? null : () => _decline(r),
                    style: TextButton.styleFrom(foregroundColor: c.error),
                    child: Text(context.t('share_course.decline_btn')),
                  ),
              ] else ...[
                FilledButton.icon(
                  onPressed: isBusy
                      ? null
                      : () => context.push('/cours/$installedId'),
                  icon: const Icon(Icons.menu_book_rounded, size: 16),
                  label: Text(context.t('share_course.open_course_btn')),
                ),
                if (canOpenStudio)
                  FilledButton.tonalIcon(
                    onPressed: isBusy ? null : () => _openInStudio(r),
                    icon: const Icon(Icons.edit_note_rounded, size: 16),
                    label: Text(context.t('share_course.open_studio_btn')),
                  ),
              ],
              if (isSent || r.status != 'pending')
                TextButton.icon(
                  onPressed: isBusy
                      ? null
                      : () => _deleteRecord(r, isSent: isSent),
                  style: TextButton.styleFrom(foregroundColor: c.textSecondary),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(context.t('common.delete')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
