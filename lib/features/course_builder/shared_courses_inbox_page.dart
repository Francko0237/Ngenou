import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/course_share_service.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_empty_state.dart';
import '../../core/widgets/app_tab_bar.dart';
import '../../core/widgets/ngenou_feedback.dart';
import '../../core/widgets/user_avatar.dart';
import '../parent/parent_course_reader_page.dart';
import 'course_studio_page.dart';

/// Boîte de réception & historique des cours partagés en interne
/// (Élève ↔ Élève et Élève → Enseignant).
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

  void _previewCourse(SharedCourseRecord record) {
    try {
      final pkg = CourseShareService.prepareImportablePackage(
        record,
        existingMatiereIds: const {},
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ParentCourseReaderPage(
            title: record.courseTitle,
            description: record.courseDescription,
            isPrivate: true,
            teacherName: record.otherName,
            customPackage: pkg,
          ),
        ),
      );
    } catch (e) {
      showUserErrorSnackBar(context, e);
    }
  }

  Future<String?> _importCourse(SharedCourseRecord record) async {
    setState(() => _busyId = record.id);
    try {
      final customProvider = context.read<CustomCoursesProvider>();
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
      await CourseShareService.updateStatus(record.id, 'imported');
      if (mounted) {
        setState(() {
          _received = _received
              .map(
                (r) => r.id == record.id ? r.copyWith(status: 'imported') : r,
              )
              .toList();
          _busyId = null;
        });
        showUserSuccessSnackBar(
          context,
          context.tRead('share_course.imported_toast', {
            'title': record.courseTitle,
          }),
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
    final importedId = await _importCourse(record);
    if (importedId == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CourseStudioPage(matiereId: importedId),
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

  Future<void> _deleteRecord(SharedCourseRecord record, {required bool isSent}) async {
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
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: isBusy ? null : () => _previewCourse(r),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: Text(context.t('share_course.preview_btn')),
              ),
              if (!isSent && r.status != 'imported') ...[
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
