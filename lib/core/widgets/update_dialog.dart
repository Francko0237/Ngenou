import 'package:material_ui/material_ui.dart';

import '../design/design_system.dart';
import '../localization/app_l10n.dart';
import '../services/app_update_service.dart';
import '../services/chat_sound_service.dart';
import '../services/in_app_updater_service.dart';

/// Boîte de dialogue de mise à jour Ngenou (Android, Windows & Linux).
/// Permet le téléchargement et l'installation directement dans l'application
/// avec barre de progression, taille de téléchargement en direct, vérification
/// SHA-256 et redémarrage automatique, tout en gardant un lien de secours vers le site.
class UpdateDialog extends StatefulWidget {
  final String versionName;
  final int versionCode;
  final String title;
  final String notes;
  final String apkUrl;
  final String windowsUrl;
  final String linuxUrl;
  final String apkSize;
  final String windowsSize;
  final String linuxSize;
  final String apkSha256;
  final String windowsSha256;
  final String linuxSha256;
  final bool forceUpdate;
  final List<Map<String, String>> features;

  const UpdateDialog({
    super.key,
    required this.versionName,
    required this.versionCode,
    required this.title,
    required this.notes,
    this.apkUrl = '',
    this.windowsUrl = '',
    this.linuxUrl = '',
    this.apkSize = '',
    this.windowsSize = '',
    this.linuxSize = '',
    this.apkSha256 = '',
    this.windowsSha256 = '',
    this.linuxSha256 = '',
    required this.forceUpdate,
    this.features = const [],
  });

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  final InAppUpdaterSession _session = InAppUpdaterSession();
  InAppUpdateProgress _progress = const InAppUpdateProgress(
    phase: InAppUpdatePhase.idle,
  );
  bool _showDowngradeOptions = false;

  ReleaseRelation get _relation => AppUpdateService.compareWithInstalled(
    remoteCode: widget.versionCode,
    remoteVersionName: widget.versionName,
  );

  bool get _effectiveForceUpdate =>
      widget.forceUpdate && _relation == ReleaseRelation.newer;

  String get _platformKey => InAppUpdaterService.currentPlatformKey();

  String get _primaryUrl => switch (_platformKey) {
    'android' => widget.apkUrl,
    'windows' => widget.windowsUrl,
    'linux' => widget.linuxUrl,
    _ => '',
  };

  String get _expectedSizeRaw => switch (_platformKey) {
    'android' => widget.apkSize,
    'windows' => widget.windowsSize,
    'linux' => widget.linuxSize,
    _ => '',
  };

  String get _expectedSha256 => switch (_platformKey) {
    'android' => widget.apkSha256,
    'windows' => widget.windowsSha256,
    'linux' => widget.linuxSha256,
    _ => '',
  };

  String? get _formattedSizeBadge {
    final bytes = InAppUpdaterService.parseSizeLabelToBytes(_expectedSizeRaw);
    if (bytes <= 0) return null;
    return InAppUpdaterService.formatBytes(bytes);
  }

  bool get _canSelfUpdate => InAppUpdaterService.canSelfUpdateOnCurrentPlatform(
    primaryUrl: _primaryUrl,
  );

  bool get _isBusy =>
      _progress.phase == InAppUpdatePhase.downloading ||
      _progress.phase == InAppUpdatePhase.verifying ||
      _progress.phase == InAppUpdatePhase.installing;

  @override
  void dispose() {
    _session.cancel();
    super.dispose();
  }

  Future<void> _startInAppUpdate() async {
    await _session.startUpdate(
      primaryUrl: _primaryUrl,
      versionName: widget.versionName,
      expectedSizeLabel: _expectedSizeRaw,
      expectedSha256: _expectedSha256,
      onProgress: (p) {
        if (!mounted) return;
        final prevPhase = _progress.phase;
        if (prevPhase == InAppUpdatePhase.verifying &&
            (p.phase == InAppUpdatePhase.installing ||
                p.phase == InAppUpdatePhase.permissionRequired ||
                p.phase == InAppUpdatePhase.completed)) {
          ChatSoundService.instance.playUpdateDone();
        }
        setState(() => _progress = p);
      },
    );
  }

  Future<void> _retryInstallExistingFile() async {
    final path = _progress.downloadedFilePath;
    if (path == null || path.isEmpty) {
      await _startInAppUpdate();
      return;
    }
    await _session.installDownloadedFile(path, (p) {
      if (!mounted) return;
      setState(() => _progress = p);
    });
  }

  void _cancelDownload() {
    _session.cancel();
    if (!mounted) return;
    setState(() {
      _progress = const InAppUpdateProgress(phase: InAppUpdatePhase.idle);
    });
  }

  Future<void> _handlePrimaryAction() async {
    if (_canSelfUpdate) {
      await _startInAppUpdate();
      return;
    }
    if (!_effectiveForceUpdate && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    await AppUpdateService.openNouveautesPage();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final relation = _relation;
    final canDismiss =
        !_effectiveForceUpdate && _progress.phase != InAppUpdatePhase.installing;
    final sizeBadge = _formattedSizeBadge;

    final badgeColor = switch (relation) {
      ReleaseRelation.newer => _effectiveForceUpdate ? c.error : c.primary,
      ReleaseRelation.current => c.success,
      ReleaseRelation.older => c.info,
    };
    final badgeIcon = switch (relation) {
      ReleaseRelation.newer => Icons.system_update_rounded,
      ReleaseRelation.current => Icons.check_circle_rounded,
      ReleaseRelation.older => Icons.history_rounded,
    };
    final headerTitle = switch (relation) {
      ReleaseRelation.newer =>
        _effectiveForceUpdate
            ? context.t('update.required_title')
            : context.t('update.title'),
      ReleaseRelation.current => context.t('update.already_up_to_date_title'),
      ReleaseRelation.older => context.t('update.installed_newer_title'),
    };

    return PopScope(
      canPop: canDismiss,
      child: AlertDialog(
        backgroundColor: c.cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sheet),
          side: BorderSide(color: c.border, width: 1.2),
        ),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        title: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF101B3A),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c.primary.withValues(alpha: 0.35),
                      width: 1.4,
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
                    width: 21,
                    height: 21,
                    decoration: BoxDecoration(
                      color: badgeColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.cardSurface, width: 2),
                    ),
                    child: Icon(
                      badgeIcon,
                      color: Colors.white,
                      size: 11.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    headerTitle,
                    style: context.text.titleLarge?.copyWith(fontSize: 18),
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        context.t('update.version_label', {
                          'version': widget.versionName,
                        }),
                        style: context.text.labelMedium?.copyWith(
                          color: badgeColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (sizeBadge != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: c.subtleSurface,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(color: c.border),
                          ),
                          child: Text(
                            context.t('update.size_badge', {'size': sizeBadge}),
                            style: context.text.labelSmall?.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420, maxHeight: 380),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.title.isNotEmpty) ...[
                  Text(
                    widget.title,
                    style: context.text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (widget.notes.isNotEmpty && !_isBusy) ...[
                  Text(
                    widget.notes,
                    style: context.text.bodyMedium?.copyWith(
                      color: c.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (widget.features.isNotEmpty && !_isBusy) ...[
                  Text(
                    context.t('update.whats_new'),
                    style: context.text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...widget.features.map(
                    (feature) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 3, right: 10),
                            child: Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: c.success,
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  feature['title'] ?? '',
                                  style: context.text.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                                if ((feature['body'] ?? '').isNotEmpty)
                                  Text(
                                    feature['body']!,
                                    style: context.text.bodySmall?.copyWith(
                                      color: c.textSecondary,
                                      height: 1.4,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_effectiveForceUpdate && !_isBusy) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.error.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: c.error,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.t('update.mandatory'),
                            style: context.text.bodySmall?.copyWith(
                              color: c.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_progress.phase == InAppUpdatePhase.idle &&
                    relation == ReleaseRelation.current) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.success.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(
                        color: c.success.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          color: c.success,
                          size: 19,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            context.t('update.already_up_to_date_banner', {
                              'current': AppUpdateService.currentVersionName,
                            }),
                            style: context.text.bodySmall?.copyWith(
                              color: c.success,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_progress.phase == InAppUpdatePhase.idle &&
                    relation == ReleaseRelation.older) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.info.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(
                        color: c.info.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              color: c.info,
                              size: 19,
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                context.t('update.installed_newer_banner', {
                                  'current': AppUpdateService.currentVersionName,
                                  'target': widget.versionName,
                                }),
                                style: context.text.bodySmall?.copyWith(
                                  color: c.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () => setState(
                              () => _showDowngradeOptions =
                                  !_showDowngradeOptions,
                            ),
                            icon: Icon(
                              _showDowngradeOptions
                                  ? Icons.keyboard_arrow_up_rounded
                                  : Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: c.info,
                            ),
                            label: Text(
                              _showDowngradeOptions
                                  ? context.t('update.see_less_options')
                                  : context.t('update.see_more_options'),
                              style: context.text.labelSmall?.copyWith(
                                color: c.info,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        if (_showDowngradeOptions) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: c.warning.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: c.warning.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.t('update.downgrade_warning'),
                                  style: context.text.bodySmall?.copyWith(
                                    color: c.textSecondary,
                                    height: 1.35,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: OutlinedButton.icon(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: c.warning,
                                      side: BorderSide(
                                        color: c.warning.withValues(alpha: 0.55),
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppRadius.button,
                                        ),
                                      ),
                                    ),
                                    onPressed: _handlePrimaryAction,
                                    icon: const Icon(
                                      Icons.download_rounded,
                                      size: 17,
                                    ),
                                    label: Text(
                                      context.t('update.downgrade_anyway', {
                                        'version': widget.versionName,
                                      }),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (_progress.phase == InAppUpdatePhase.idle &&
                    relation == ReleaseRelation.newer &&
                    !_canSelfUpdate) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(
                        color: c.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.open_in_new_rounded,
                          size: 16,
                          color: c.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            context.t('update.redirect_hint'),
                            style: context.text.bodySmall?.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_progress.phase != InAppUpdatePhase.idle) ...[
                  const SizedBox(height: 10),
                  _buildStatusPanel(context),
                ],
              ],
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: _buildActions(context),
      ),
    );
  }

  Widget _buildStatusPanel(BuildContext context) {
    final c = context.colors;
    final phase = _progress.phase;

    if (phase == InAppUpdatePhase.permissionRequired) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.warning.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.security_rounded, color: c.warning, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                context.t('update.permission_needed'),
                style: context.text.bodySmall?.copyWith(
                  color: c.textPrimary,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (phase == InAppUpdatePhase.error) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.error.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppRadius.chip),
          border: Border.all(color: c.error.withValues(alpha: 0.32)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: c.error, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _progress.errorMessage ?? context.t('update.install_error'),
                style: context.text.bodySmall?.copyWith(
                  color: c.error,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final statusTitle = switch (phase) {
      InAppUpdatePhase.downloading => context.t('update.downloading_title'),
      InAppUpdatePhase.verifying => context.t('update.verifying_title'),
      InAppUpdatePhase.installing => context.t('update.installing_title'),
      InAppUpdatePhase.completed => context.t('update.installing_title'),
      _ => '',
    };

    final ratio = phase == InAppUpdatePhase.downloading
        ? _progress.progress
        : (phase == InAppUpdatePhase.verifying ||
                phase == InAppUpdatePhase.installing ||
                phase == InAppUpdatePhase.completed
            ? 1.0
            : null);

    final pctText = ratio != null ? '${(ratio * 100).round()}%' : null;
    final receivedStr = InAppUpdaterService.formatBytes(_progress.receivedBytes);
    final totalStr = _progress.totalBytes > 0
        ? InAppUpdaterService.formatBytes(_progress.totalBytes)
        : (_formattedSizeBadge ?? '—');
    final speedStr = _progress.speedBytesPerSec > 0
        ? '${InAppUpdaterService.formatBytes(_progress.speedBytesPerSec.round())}/s'
        : null;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.subtleSurface,
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: c.primary.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  statusTitle,
                  style: context.text.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
              ),
              if (_progress.activeSourceLabel != null &&
                  phase == InAppUpdatePhase.downloading)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: c.cardSurface,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    _progress.activeSourceLabel!,
                    style: context.text.labelSmall?.copyWith(
                      fontSize: 9.5,
                      color: c.textSecondary,
                    ),
                  ),
                ),
              if (pctText != null)
                Text(
                  pctText,
                  style: context.text.labelMedium?.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: phase == InAppUpdatePhase.verifying ? null : ratio,
              minHeight: 8,
              backgroundColor: c.cardSurface,
              valueColor: AlwaysStoppedAnimation(
                phase == InAppUpdatePhase.installing ||
                        phase == InAppUpdatePhase.completed
                    ? c.success
                    : c.primary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  phase == InAppUpdatePhase.installing ||
                          phase == InAppUpdatePhase.completed
                      ? context.t('update.restarting_hint')
                      : context.t('update.progress_bytes', {
                          'received': receivedStr,
                          'total': totalStr,
                        }),
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 11,
                    color: c.textSecondary,
                  ),
                ),
              ),
              if (speedStr != null && phase == InAppUpdatePhase.downloading)
                Text(
                  speedStr,
                  style: context.text.labelSmall?.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: c.textSecondary,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildActions(BuildContext context) {
    final c = context.colors;
    final phase = _progress.phase;

    if (phase == InAppUpdatePhase.downloading) {
      return [
        TextButton(
          onPressed: _cancelDownload,
          child: Text(
            context.t('update.cancel_download'),
            style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600),
          ),
        ),
      ];
    }

    if (phase == InAppUpdatePhase.verifying ||
        phase == InAppUpdatePhase.installing) {
      return const [];
    }

    if (phase == InAppUpdatePhase.permissionRequired) {
      return [
        TextButton(
          onPressed: () => InAppUpdaterService.openAndroidInstallPermissionSettings(),
          child: Text(
            context.t('update.permission_open_settings'),
            style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600),
          ),
        ),
        FilledButton.icon(
          onPressed: _retryInstallExistingFile,
          style: FilledButton.styleFrom(
            backgroundColor: c.primary,
            foregroundColor: c.onPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          icon: const Icon(Icons.install_mobile_rounded, size: 18),
          label: Text(
            context.t('update.permission_install_now'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ];
    }

    if (phase == InAppUpdatePhase.error) {
      return [
        TextButton(
          onPressed: () => AppUpdateService.openNouveautesPage(),
          child: Text(
            context.t('update.open_website_fallback'),
            style: TextStyle(color: c.textSecondary, fontWeight: FontWeight.w600),
          ),
        ),
        FilledButton.icon(
          onPressed: _startInAppUpdate,
          style: FilledButton.styleFrom(
            backgroundColor: c.primary,
            foregroundColor: c.onPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: Text(
            context.t('update.retry_download'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ];
    }

    final relation = _relation;
    if (relation == ReleaseRelation.current ||
        relation == ReleaseRelation.older) {
      return [
        TextButton(
          onPressed: () => AppUpdateService.openNouveautesPage(),
          child: Text(
            context.t('update.open_website_fallback'),
            style: TextStyle(
              color: c.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          style: FilledButton.styleFrom(
            backgroundColor: c.primary,
            foregroundColor: c.onPrimary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          child: Text(
            context.t('update.close_dialog'),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ];
    }

    return [
      if (!_effectiveForceUpdate)
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            context.t('update.later'),
            style: TextStyle(
              color: c.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (_canSelfUpdate)
        TextButton(
          onPressed: () => AppUpdateService.openNouveautesPage(),
          child: Text(
            context.t('update.open_website_fallback'),
            style: TextStyle(
              color: c.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      FilledButton.icon(
        onPressed: _handlePrimaryAction,
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        ),
        icon: const Icon(Icons.system_update_alt_rounded, size: 18),
        label: Text(
          context.t('update.update_now'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    ];
  }
}
