import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path_helper;
import 'package:path_provider/path_provider.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/providers/locale_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/providers/theme_provider.dart';
import '../../core/providers/schedule_provider.dart';
import '../../core/widgets/language_switcher.dart';
import '../../core/services/focus_mode_service.dart';
import '../../core/services/schedule_notification_service.dart';
import '../../core/services/adaptive_feed_service.dart';
import '../../core/services/app_feedback_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/chat_sound_service.dart';
import '../../core/services/parent_monitoring_service.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/connectivity_service.dart';
import 'package:go_router/go_router.dart';
import '../auth/login_page.dart';
import '../splash/onboarding_page.dart';
import '../accueil/widgets/first_steps_checklist_card.dart';
import 'edit_profile_page.dart';
import 'privacy_policy_page.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/tutorial_service.dart';
import '../../core/widgets/app_bottom_sheet.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_section_label.dart';
import '../../core/widgets/app_settings_tile.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/tutorial_overlay.dart';
import '../../core/widgets/user_avatar.dart';

class ParametresPage extends StatefulWidget {
  const ParametresPage({super.key});

  @override
  State<ParametresPage> createState() => _ParametresPageState();
}

class _ParametresPageState extends State<ParametresPage>
    with WidgetsBindingObserver {
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlaying = false;
  String? _playingSound;
  bool _batteryExempted = false;
  late String _username;
  String _userRole = 'student';
  bool _notifFriends = true;
  bool _notifInteractions = true;
  bool _appSoundsEnabled = true;
  String _schoolLevel = 'secondaire';
  String? _schoolGrade;
  String? _studentCode;
  List<LinkedParentItem> _linkedParents = const [];
  bool _regenCodeLoading = false;
  String? _avatarUrl;

  /// Résout le nom, l'avatar, le rôle et le niveau directement depuis le
  /// currentUser synchrone, sans attendre le Future → aucun flash au premier build.
  void _initFromCurrentUser() {
    final user = AuthService.currentUser;
    if (user?.userMetadata != null) {
      final meta = user!.userMetadata!;
      final name =
          (meta['username'] ?? meta['full_name'] ?? meta['name']) as String?;
      _username = (name != null && name.trim().isNotEmpty)
          ? name.trim().split(' ').first
          : 'Ami';
    } else {
      _username = 'Ami';
    }
    // Rôle, niveau et avatar — getters synchrones alimentés par warmUpCache()
    _userRole = AuthService.cachedRole;
    _schoolLevel = AuthService.cachedSchoolLevel;
    _schoolGrade = AuthService.cachedSchoolGrade;
    _avatarUrl = AuthService.cachedAvatarUrl;
  }

  // ── Clés pour le tutoriel interactif des paramètres ─────────────────────────
  final GlobalKey _keyAccountCard = GlobalKey();
  final GlobalKey _keyAppearanceCard = GlobalKey();
  final GlobalKey _keyFocusCard = GlobalKey();
  final GlobalKey _keyAlarmsCard = GlobalKey();
  final GlobalKey _keyHelpCard = GlobalKey();
  final GlobalKey _keyGuideBtn = GlobalKey();

  // ── Navigation latérale desktop (Master-Detail) ─────────────────────────────
  final ScrollController _desktopScrollCtrl = ScrollController();
  String _activeDesktopCategory = 'account';

  bool _showTutorial = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initFromCurrentUser(); // synchrone — aucun flash au premier build
    _loadUsername(); // async — met à jour si le cache local diffère
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _playingSound = null;
        });
      }
    });
    _audioPlayer.onPlayerStateChanged.listen((state) {
      debugPrint('AudioPlayer state: $state');
    });
    if (Platform.isAndroid) {
      _checkBatteryExemption();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkTutorial();
    });
  }

  Future<void> _checkTutorial() async {
    final should = await TutorialService.shouldShow('parametres');
    if (should && mounted) setState(() => _showTutorial = true);
  }

  void _dismissTutorial() {
    if (mounted) setState(() => _showTutorial = false);
  }

  void _startTutorial() {
    TutorialService.reset('parametres').then((_) {
      if (mounted) setState(() => _showTutorial = true);
    });
  }

  List<TutorialStep> _buildTutorialSteps() {
    return [
      TutorialStep(
        targetKey: _keyAccountCard,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(8),
        category: context.tRead('tutorials.set_cat_acc'),
        icon: Icons.account_circle_rounded,
        title: context.tRead('tutorials.set_title_acc'),
        description: context.tRead('tutorials.set_desc_acc'),
        highlights: context.tRead('tutorials.set_hl_acc').split('|'),
        onEnter: () {
          if (mounted && context.isDesktop) _selectDesktopCategory('account');
        },
      ),
      TutorialStep(
        targetKey: _keyAppearanceCard,
        spotShape: SpotShape.roundedRect,
        spotRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        category: context.tRead('tutorials.set_cat_app'),
        icon: Icons.palette_rounded,
        title: context.tRead('tutorials.set_title_app'),
        description: context.tRead('tutorials.set_desc_app'),
        highlights: context.tRead('tutorials.set_hl_app').split('|'),
        onEnter: () {
          if (mounted && context.isDesktop) {
            _selectDesktopCategory('appearance');
          }
        },
      ),
      if (_userRole != 'parent')
        TutorialStep(
          targetKey: _keyFocusCard,
          spotShape: SpotShape.roundedRect,
          spotRadius: 20,
          padding: const EdgeInsets.all(8),
          category: context.tRead('tutorials.set_cat_focus'),
          icon: Icons.center_focus_strong_rounded,
          title: context.tRead('tutorials.set_title_focus'),
          description: context.tRead('tutorials.set_desc_focus'),
          highlights: context.tRead('tutorials.set_hl_focus').split('|'),
          onEnter: () {
            if (mounted && context.isDesktop) _selectDesktopCategory('focus');
          },
        ),
      if (_userRole != 'parent')
        TutorialStep(
          targetKey: _keyAlarmsCard,
          spotShape: SpotShape.roundedRect,
          spotRadius: 20,
          padding: const EdgeInsets.all(8),
          category: context.tRead('tutorials.set_cat_alarm'),
          icon: Icons.alarm_rounded,
          title: context.tRead('tutorials.set_title_alarm'),
          description: context.tRead('tutorials.set_desc_alarm'),
          highlights: context.tRead('tutorials.set_hl_alarm').split('|'),
          onEnter: () {
            if (mounted && context.isDesktop) _selectDesktopCategory('alarms');
          },
        ),
      TutorialStep(
        targetKey: _keyHelpCard,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(8),
        category: context.tRead('tutorials.set_cat_help'),
        icon: Icons.explore_rounded,
        title: context.tRead('tutorials.set_title_help'),
        description: context.tRead('tutorials.set_desc_help'),
        highlights: context.tRead('tutorials.set_hl_help').split('|'),
        onEnter: () {
          if (mounted && context.isDesktop) _selectDesktopCategory('help');
        },
      ),
    ];
  }

  String get _schoolLevelLabel {
    if (_schoolGrade != null && _schoolGrade!.isNotEmpty) {
      final isEn = Localizations.localeOf(context).languageCode == 'en';
      return SchoolGrades.label(_schoolGrade, fallbackLevel: _schoolLevel, english: isEn);
    }
    switch (_schoolLevel) {
      case 'primaire':
        return context.tRead('settings.level_primary');
      case 'secondaire':
        return context.tRead('settings.level_secondary_full');
      case 'superieur':
        return context.tRead('settings.level_higher');
      default:
        return context.tRead('settings.level_secondary');
    }
  }

  Future<void> _loadUsername() async {
    final name = await AuthService.getUsername();
    final role = await AuthService.getUserRole();
    final level = await AuthService.getSchoolLevel();
    final grade = await AuthService.getSchoolGrade();
    String? studentCode;
    List<LinkedParentItem> linkedParents = const [];
    if (role == 'student' && AuthService.isAuthenticated) {
      studentCode = await AuthService.getStudentCode();
      try {
        linkedParents = await ParentMonitoringService.getMyLinkedParents();
      } catch (_) {}
    }
    final nf = await SocialNotificationsService.isFriendNotifEnabled();
    final ni = await SocialNotificationsService.isInteractionNotifEnabled();
    final appSounds = await ChatSoundService.instance.loadPreferences();
    // Lire l'avatar depuis profiles Supabase :
    // Priorité : photo choisie par l'utilisateur → photo Google → initiale colorée
    final publicFields = await SocialProfileService.getMyPublicFields();
    final dbUrl = publicFields['avatar_url'] as String?;
    final googleUrl = AuthService.googleAvatarUrl;
    final resolvedUrl = (dbUrl != null && dbUrl.trim().isNotEmpty)
        ? dbUrl.trim()
        : googleUrl;
    await AuthService.cacheAvatarUrl(
      (dbUrl != null && dbUrl.trim().isNotEmpty) ? dbUrl.trim() : null,
    );
    if (mounted) {
      setState(() {
        _username = name;
        _userRole = role;
        _schoolLevel = level ?? 'secondaire';
        _schoolGrade = grade;
        _studentCode = studentCode;
        _linkedParents = linkedParents;
        _notifFriends = nf;
        _notifInteractions = ni;
        _appSoundsEnabled = appSounds;
        _avatarUrl = resolvedUrl;
      });
    }
  }

  Future<void> _confirmRegenerateStudentCode() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('parent.regen_code_title')),
        content: Text(ctx.tRead('parent.regen_code_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('parent.regen_code_action')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _regenCodeLoading = true);
    try {
      final newCode = await ParentMonitoringService.regenerateStudentCode();
      if (mounted) {
        setState(() {
          _studentCode = newCode;
          _regenCodeLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tRead('parent.regen_code_done'))),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _regenCodeLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _confirmRevokeParent(LinkedParentItem parent) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('parent.revoke_parent_title')),
        content: Text(
          ctx.tRead('parent.revoke_parent_body', {'name': parent.username}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ctx.colors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tRead('parent.revoke_parent_action')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ParentMonitoringService.unlinkParentStudent(parent.linkId);
      await _loadUsername();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tRead('parent.revoke_parent_done', {'name': parent.username}),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Widget _buildStudentCodeCard(BuildContext context) {
    final c = context.colors;
    final eligible = SchoolGrades.isEligibleForParent(_schoolLevel, _schoolGrade);
    final formatted = (_studentCode != null && _studentCode!.isNotEmpty)
        ? ParentMonitoringService.formatStudentCode(_studentCode!)
        : '— — — —';

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.qr_code_2_rounded, color: c.primary, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t('parent.student_code_title'),
                      style: context.text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      eligible
                          ? context.t('parent.student_code_eligible')
                          : context.t('parent.student_code_ineligible'),
                      style: context.text.bodySmall?.copyWith(
                        color: eligible ? c.success : c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: c.subtleSurface,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    formatted,
                    style: context.text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.5,
                      color: c.primary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: context.t('parent.copy_code'),
                  icon: const Icon(Icons.copy_rounded, size: 20),
                  onPressed: (_studentCode == null || _studentCode!.isEmpty)
                      ? null
                      : () async {
                          await Clipboard.setData(
                            ClipboardData(text: _studentCode!),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(context.tRead('parent.code_copied')),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                ),
                IconButton(
                  tooltip: context.t('parent.regen_code_action'),
                  icon: _regenCodeLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 20),
                  onPressed: _regenCodeLoading
                      ? null
                      : _confirmRegenerateStudentCode,
                ),
              ],
            ),
          ),
          if (!eligible) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _openEditProfile,
              icon: const Icon(Icons.edit_rounded, size: 16),
              label: Text(context.t('parent.set_grade_cta')),
            ),
          ],
          if (_linkedParents.isNotEmpty) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: c.divider),
            const SizedBox(height: 10),
            Text(
              context.t('parent.linked_parents_title'),
              style: context.text.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            ..._linkedParents.map(
              (p) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    UserAvatar(
                      name: p.username,
                      avatarUrl: p.avatarUrl,
                      radius: 16,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        p.username,
                        style: context.text.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _confirmRevokeParent(p),
                      style: TextButton.styleFrom(
                        foregroundColor: c.error,
                      ),
                      child: Text(context.t('parent.revoke_parent_action')),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _openEditProfile() async {
    final updated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (context) => const EditProfilePage()),
    );
    if (updated == true || mounted) {
      await _loadUsername();
      setState(() {});
    }
  }

  Future<void> _handleLogout() async {
    final c = context.colors;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('settings.logout_confirm_title')),
        content: Text(ctx.t('settings.logout_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.t('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: c.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.t('settings.logout_action')),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await AuthService.signOut();
      if (mounted) {
        context.read<ProgressionProvider>().clearInMemoryCache();
      }
      await _loadUsername();
      if (mounted) context.go('/login');
    }
  }

  Future<void> _handleDeleteAccount() async {
    final c = context.colors;
    final confirmFirst = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: c.error, size: 28),
            const SizedBox(width: 10),
            Expanded(child: Text(ctx.t('settings.delete_title'))),
          ],
        ),
        content: Text(ctx.t('settings.delete_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.t('common.cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: c.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.t('settings.delete_continue')),
          ),
        ],
      ),
    );

    if (confirmFirst != true || !mounted) return;

    final confirmFinal = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.t('settings.delete_final_title')),
        content: Text(ctx.t('settings.delete_final_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.t('settings.delete_abort')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: c.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.t('settings.delete_forever')),
          ),
        ],
      ),
    );

    if (confirmFinal == true && mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            Center(child: CircularProgressIndicator(color: c.primary)),
      );

      try {
        await AuthService.deleteAccount();
        if (mounted) {
          context.read<ProgressionProvider>().clearInMemoryCache();
        }
        await _loadUsername();
        if (mounted) {
          Navigator.of(context, rootNavigator: true).pop(); // dismiss loading
          context.go('/login');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppL10n.tr('settings.delete_done')),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          Navigator.of(context, rootNavigator: true).pop(); // dismiss loading
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppL10n.tr('settings.delete_error', {'error': '$e'})),
              backgroundColor: c.error,
            ),
          );
        }
      }
    }
  }

  Future<void> _checkBatteryExemption() async {
    final exempted =
        await ScheduleNotificationService.isBatteryOptimizationExempted();
    if (mounted) setState(() => _batteryExempted = exempted);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _audioPlayer.dispose();
    _desktopScrollCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<ThemeProvider>().refreshNotificationSilence();
      if (Platform.isAndroid) _checkBatteryExemption();
    }
  }

  Future<void> _togglePreview(String soundName) async {
    if (_isPlaying && _playingSound == soundName) {
      await _audioPlayer.stop();
      setState(() {
        _isPlaying = false;
        _playingSound = null;
      });
      return;
    }

    try {
      await _audioPlayer.stop();
      await _audioPlayer.setVolume(1.0);

      // Force le stream ALARM sur Android pour que la preview soit
      // représentative du vrai comportement de l'alarme.
      if (Platform.isAndroid) {
        await _audioPlayer.setAudioContext(
          AudioContext(
            android: const AudioContextAndroid(
              audioFocus: AndroidAudioFocus.gain,
              isSpeakerphoneOn: false,
              stayAwake: false,
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.alarm,
              audioMode: AndroidAudioMode.normal,
            ),
          ),
        );
      }

      // Petit délai pour éviter les conflits avec le stop précédent
      await Future.delayed(const Duration(milliseconds: 100));

      if (soundName == 'system') {
        await _audioPlayer.play(AssetSource('audio/alarm_classic.wav'));
      } else if (soundName.startsWith('/') || soundName.startsWith('file://')) {
        final path = soundName.startsWith('file://')
            ? Uri.parse(soundName).toFilePath()
            : soundName;
        final file = File(path);
        if (!await file.exists()) {
          debugPrint('Sound file does not exist: $path');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppL10n.tr('settings.audio_not_found')),
              ),
            );
          }
          return;
        }
        await _audioPlayer.play(DeviceFileSource(path));
      } else {
        await _audioPlayer.play(AssetSource('audio/$soundName.wav'));
      }
      setState(() {
        _isPlaying = true;
        _playingSound = soundName;
      });
    } catch (e) {
      debugPrint('Error playing preview: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppL10n.tr('settings.audio_play_error', {'error': '$e'}))),
        );
      }
    }
  }

  Future<void> _pickCustomSound(ThemeProvider themeProvider) async {
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.audio,
        allowMultiple: false,
      );
      if (result != null && result.files.single.path != null) {
        final pickedPath = result.files.single.path!;
        final pickedFile = File(pickedPath);

        if (!await pickedFile.exists()) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppL10n.tr('settings.audio_inaccessible')),
              ),
            );
          }
          return;
        }

        Directory appDir;
        if (Platform.isAndroid) {
          final extDirs = await getExternalStorageDirectories(
            type: StorageDirectory.music,
          );
          appDir = extDirs != null && extDirs.isNotEmpty
              ? extDirs.first
              : await getApplicationDocumentsDirectory();
        } else {
          appDir = await getApplicationDocumentsDirectory();
        }

        final fileName = path_helper.basename(pickedPath);
        final savedFile = await pickedFile.copy(
          path_helper.join(appDir.path, fileName),
        );

        if (!await savedFile.exists()) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(AppL10n.tr('settings.audio_copy_error')),
              ),
            );
          }
          return;
        }

        await themeProvider.setAlarmSound(savedFile.path);
        if (mounted) {
          final scheduleProvider = context.read<ScheduleProvider>();
          await scheduleProvider.rescheduleAllTasks();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  AppL10n.tr('settings.ringtone_set', {'name': path_helper.basename(savedFile.path)}),
                ),
              ),
            );
          }
        }

        await _togglePreview(savedFile.path);
      }
    } catch (e) {
      debugPrint('Error picking sound: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppL10n.tr('settings.audio_load_error', {'error': '$e'})),
          ),
        );
      }
    }
  }

  String _getSoundDisplayName(String soundPath) {
    if (soundPath == 'alarm_classic') return context.tRead('settings.sound_classic');
    if (soundPath == 'alarm_digital') return context.tRead('settings.sound_digital');
    if (soundPath == 'alarm_gentle') return context.tRead('settings.sound_gentle');
    if (soundPath == 'system') return context.tRead('settings.sound_system');
    if (soundPath.startsWith('/') || soundPath.startsWith('file://')) {
      return context.tRead('settings.sound_custom_prefix', {'name': path_helper.basename(soundPath)});
    }
    return soundPath;
  }

  Future<void> _showSoundSelectorDialog(
    BuildContext context,
    ThemeProvider themeProvider,
  ) {
    final c = context.colors;
    void closeSheet(BuildContext ctx) {
      _audioPlayer.stop();
      if (mounted) {
        setState(() {
          _isPlaying = false;
          _playingSound = null;
        });
      }
      Navigator.pop(ctx);
    }

    return showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final currentSound = themeProvider.alarmSound;
            return AppBottomSheet(
              title: ctx.t('settings.choose_ringtone'),
              onClose: () => closeSheet(ctx),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.lg,
                ),
                child: RadioGroup<String>(
                  groupValue: currentSound,
                  onChanged: (val) async {
                    if (val == null) return;
                    await themeProvider.setAlarmSound(val);
                    if (!ctx.mounted) return;
                    final scheduleProvider = ctx.read<ScheduleProvider>();
                    await scheduleProvider.rescheduleAllTasks();
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildSoundOption(
                        ctx,
                        'alarm_classic',
                        '🔔 ${ctx.t('settings.sound_classic')}',
                        setSheetState,
                      ),
                      _buildSoundOption(
                        ctx,
                        'alarm_digital',
                        '⚡ ${ctx.t('settings.sound_digital')}',
                        setSheetState,
                      ),
                      _buildSoundOption(
                        ctx,
                        'alarm_gentle',
                        '🍃 ${ctx.t('settings.sound_gentle')}',
                        setSheetState,
                      ),
                      _buildSoundOption(
                        ctx,
                        'system',
                        '🎵 ${ctx.t('settings.sound_system_short')}',
                        setSheetState,
                      ),
                      Divider(height: 1, color: c.divider),
                      ListTile(
                        leading: Icon(
                          Icons.file_open_rounded,
                          color: c.primary,
                        ),
                        title: Text(ctx.t('settings.choose_audio_file')),
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickCustomSound(themeProvider);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSoundOption(
    BuildContext dialogContext,
    String value,
    String label,
    StateSetter setDialogState,
  ) {
    final c = dialogContext.colors;
    final isOptionPlaying = _isPlaying && _playingSound == value;
    return RadioListTile<String>(
      title: Text(label),
      value: value,
      activeColor: c.primary,
      secondary: IconButton(
        icon: Icon(
          isOptionPlaying
              ? Icons.stop_circle_outlined
              : Icons.play_circle_outline,
          color: c.primary,
        ),
        onPressed: () async {
          if (isOptionPlaying) {
            await _audioPlayer.stop();
            setState(() {
              _isPlaying = false;
              _playingSound = null;
            });
            setDialogState(() {});
          } else {
            await _togglePreview(value);
            setDialogState(() {});
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final syncService = context.watch<SyncService>();
    final connectivity = context.watch<ConnectivityService>();
    final user = AuthService.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.colors;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: c.background,
          appBar: AppBar(
            backgroundColor: c.background,
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 20,
            title: Text(context.t('settings.title'), style: context.text.headlineMedium),
            centerTitle: false,
            actions: [
              IconButton(
                key: _keyGuideBtn,
                tooltip: context.t('settings.guide_tooltip'),
                icon: Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 22,
                  color: c.primary,
                ),
                onPressed: _startTutorial,
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, color: c.divider),
            ),
          ),
          body: context.isDesktop
              ? _buildDesktopBody(
                  context: context,
                  themeProvider: themeProvider,
                  syncService: syncService,
                  connectivity: connectivity,
                  isDark: isDark,
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppBreakpoints.feedMaxWidth,
                    ),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        48,
                      ),
                      children: [
                        AppSectionLabel(context.t('settings.section_account')),
                        _buildAccountCard(
                          context: context,
                          syncService: syncService,
                          connectivity: connectivity,
                        ),
                        if (user != null) ...[
                          const SizedBox(height: 16),
                          _buildRoleShortcutsCard(context),
                        ],
                        if (user != null && _userRole == 'student') ...[
                          const SizedBox(height: 16),
                          _buildStudentCodeCard(context),
                        ],
                        if (user != null && _userRole != 'parent') ...[
                          const SizedBox(height: 20),
                          AppSectionLabel(
                            context.t('settings.section_social_focus'),
                          ),
                          _buildSocialCard(context),
                        ],
                        const SizedBox(height: 20),
                        AppSectionLabel(
                          context.t('settings.section_appearance'),
                        ),
                        _buildAppearanceCard(
                          context: context,
                          themeProvider: themeProvider,
                          isDark: isDark,
                        ),
                        if (_userRole != 'parent') ...[
                          const SizedBox(height: 20),
                          AppSectionLabel(context.t('settings.section_focus')),
                          _buildFocusCard(
                            context: context,
                            themeProvider: themeProvider,
                          ),
                          const SizedBox(height: 20),
                          AppSectionLabel(context.t('settings.section_alarms')),
                          _buildAlarmsCard(
                            context: context,
                            themeProvider: themeProvider,
                          ),
                        ],
                        const SizedBox(height: 20),
                        AppSectionLabel(context.t('settings.section_about')),
                        _buildAboutCard(context),
                        const SizedBox(height: 20),
                        AppSectionLabel(context.t('settings.section_help')),
                        _buildHelpCard(context),
                        if (user != null) ...[
                          const SizedBox(height: 32),
                          AppButton(
                            label: context.t('settings.logout'),
                            icon: Icons.logout_rounded,
                            color: c.error,
                            fullWidth: true,
                            onPressed: _handleLogout,
                          ),
                          const SizedBox(height: 14),
                          AppButton(
                            label: context.t('settings.delete_account'),
                            icon: Icons.delete_forever_rounded,
                            variant: AppButtonVariant.outlined,
                            color: c.error,
                            fullWidth: true,
                            onPressed: _handleDeleteAccount,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
        if (_showTutorial)
          TutorialOverlay(
            tutorialId: 'parametres',
            steps: _buildTutorialSteps(),
            onDone: _dismissTutorial,
          ),
      ],
    );
  }

  void _selectDesktopCategory(String id) {
    if (_activeDesktopCategory == id) return;
    setState(() => _activeDesktopCategory = id);
    if (_desktopScrollCtrl.hasClients) {
      _desktopScrollCtrl.jumpTo(0);
    }
  }

  Widget _buildDesktopBody({
    required BuildContext context,
    required ThemeProvider themeProvider,
    required SyncService syncService,
    required ConnectivityService connectivity,
    required bool isDark,
  }) {
    final c = context.colors;
    final user = AuthService.currentUser;

    final isParent = _userRole == 'parent';
    final navItems =
        <({String id, IconData icon, IconData activeIcon, String label})>[
          (
            id: 'account',
            icon: Icons.person_outline_rounded,
            activeIcon: Icons.person_rounded,
            label: context.t('settings.section_account'),
          ),
          (
            id: 'appearance',
            icon: Icons.palette_outlined,
            activeIcon: Icons.palette_rounded,
            label: context.t('settings.section_appearance'),
          ),
          if (!isParent)
            (
              id: 'focus',
              icon: Icons.center_focus_strong_outlined,
              activeIcon: Icons.center_focus_strong_rounded,
              label: context.t('settings.section_focus'),
            ),
          if (!isParent)
            (
              id: 'alarms',
              icon: Icons.alarm_outlined,
              activeIcon: Icons.alarm_rounded,
              label: context.t('settings.section_alarms'),
            ),
          (
            id: 'help',
            icon: Icons.help_outline_rounded,
            activeIcon: Icons.help_rounded,
            label: context.t('settings.section_help'),
          ),
        ];

    final effectiveCategory = navItems.any((it) => it.id == _activeDesktopCategory)
        ? _activeDesktopCategory
        : 'account';
    final activeItem = navItems.firstWhere(
      (it) => it.id == effectiveCategory,
      orElse: () => navItems.first,
    );

    Widget buildCategoryHeader() {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(activeItem.activeIcon, color: c.primary, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeItem.label,
                      style: context.text.headlineMedium?.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      context.t('settings.desktop_subtitle'),
                      style: context.text.bodySmall?.copyWith(
                        color: c.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Divider(height: 1, color: c.divider),
          const SizedBox(height: 22),
        ],
      );
    }

    Widget buildDangerZoneCard() {
      return AppCard(
        padding: const EdgeInsets.all(20),
        highlightColor: c.error.withValues(alpha: 0.4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 14,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('settings.section_danger_zone'),
                    style: context.text.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.t('settings.danger_zone_desc'),
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                AppButton(
                  label: context.t('settings.logout'),
                  icon: Icons.logout_rounded,
                  color: c.error,
                  onPressed: _handleLogout,
                ),
                AppButton(
                  label: context.t('settings.delete_account'),
                  icon: Icons.delete_forever_rounded,
                  variant: AppButtonVariant.outlined,
                  color: c.error,
                  onPressed: _handleDeleteAccount,
                ),
              ],
            ),
          ],
        ),
      );
    }

    Widget buildSelectedCategory() {
      switch (effectiveCategory) {
        case 'appearance':
          return Column(
            key: const ValueKey('cat_appearance'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildCategoryHeader(),
              _buildAppearanceCard(
                context: context,
                themeProvider: themeProvider,
                isDark: isDark,
              ),
            ],
          );
        case 'focus':
          return Column(
            key: const ValueKey('cat_focus'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildCategoryHeader(),
              _buildFocusCard(context: context, themeProvider: themeProvider),
              if (user != null) ...[
                const SizedBox(height: 24),
                AppSectionLabel(context.t('settings.section_social_focus')),
                _buildSocialCard(context),
              ],
            ],
          );
        case 'alarms':
          return Column(
            key: const ValueKey('cat_alarms'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildCategoryHeader(),
              _buildAlarmsCard(context: context, themeProvider: themeProvider),
            ],
          );
        case 'help':
          return Column(
            key: const ValueKey('cat_help'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildCategoryHeader(),
              _buildHelpCard(context),
              const SizedBox(height: 24),
              AppSectionLabel(context.t('settings.section_about')),
              _buildAboutCard(context),
            ],
          );
        case 'account':
        default:
          return Column(
            key: const ValueKey('cat_account'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildCategoryHeader(),
              _buildAccountCard(
                context: context,
                syncService: syncService,
                connectivity: connectivity,
                isDesktop: true,
              ),
              if (user != null) ...[
                const SizedBox(height: 16),
                _buildRoleShortcutsCard(context),
              ],
              if (user != null && _userRole == 'student') ...[
                const SizedBox(height: 16),
                _buildStudentCodeCard(context),
              ],
              if (user != null) ...[
                const SizedBox(height: 24),
                AppSectionLabel(context.t('settings.section_danger_zone')),
                buildDangerZoneCard(),
              ],
            ],
          );
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Rail latéral de catégories (Master) ───────────────────────────────
        Container(
          width: 276,
          decoration: BoxDecoration(
            color: c.cardSurface.withValues(alpha: isDark ? 0.55 : 0.7),
            border: Border(right: BorderSide(color: c.divider)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          UserAvatar(
                            name: _username,
                            avatarUrl: _avatarUrl,
                            radius: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _username,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall,
                            ),
                          ),
                          IconButton(
                            tooltip: context.t('settings.edit_profile'),
                            constraints: const BoxConstraints.tightFor(
                              width: 32,
                              height: 32,
                            ),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: c.primary,
                            ),
                            onPressed: _openEditProfile,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildRoleBadge(),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    context.t('settings.nav_categories').toUpperCase(),
                    style: context.text.labelSmall?.copyWith(
                      color: c.textSecondary,
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                for (final item in navItems)
                  _buildDesktopNavItem(
                    context: context,
                    icon: item.icon,
                    activeIcon: item.activeIcon,
                    label: item.label,
                    active: effectiveCategory == item.id,
                    onTap: () => _selectDesktopCategory(item.id),
                  ),
              ],
            ),
          ),
        ),

        // ── Panneau de détail à droite (Detail) ───────────────────────────────
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: SingleChildScrollView(
                controller: _desktopScrollCtrl,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(32, 28, 32, 56),
                child: _showTutorial
                    // Pendant le tutoriel, toutes les cartes restent montées
                    // pour que chaque GlobalKey soit ciblable.
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSectionLabel(
                            context.t('settings.section_account'),
                          ),
                          _buildAccountCard(
                            context: context,
                            syncService: syncService,
                            connectivity: connectivity,
                            isDesktop: true,
                          ),
                          const SizedBox(height: 20),
                          AppSectionLabel(
                            context.t('settings.section_appearance'),
                          ),
                          _buildAppearanceCard(
                            context: context,
                            themeProvider: themeProvider,
                            isDark: isDark,
                          ),
                          if (!isParent) ...[
                            const SizedBox(height: 20),
                            AppSectionLabel(context.t('settings.section_focus')),
                            _buildFocusCard(
                              context: context,
                              themeProvider: themeProvider,
                            ),
                            const SizedBox(height: 20),
                            AppSectionLabel(context.t('settings.section_alarms')),
                            _buildAlarmsCard(
                              context: context,
                              themeProvider: themeProvider,
                            ),
                          ],
                          const SizedBox(height: 20),
                          AppSectionLabel(context.t('settings.section_help')),
                          _buildHelpCard(context),
                        ],
                      )
                    : AnimatedSwitcher(
                        duration: AppDurations.fast,
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeIn,
                        transitionBuilder: (child, anim) =>
                            FadeTransition(opacity: anim, child: child),
                        child: buildSelectedCategory(),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopNavItem({
    required BuildContext context,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: AnimatedContainer(
        duration: AppDurations.fast,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: active ? c.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            hoverColor: active
                ? Colors.transparent
                : c.primary.withValues(alpha: 0.06),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: AppDurations.fast,
                    curve: Curves.easeOutCubic,
                    width: 3.5,
                    height: active ? 20 : 0,
                    decoration: BoxDecoration(
                      color: c.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  SizedBox(width: active ? 10 : 13.5),
                  Icon(
                    active ? activeIcon : icon,
                    size: 19,
                    color: active ? c.primary : c.textSecondary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium?.copyWith(
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? c.primary : c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAccountCard({
    required BuildContext context,
    required SyncService syncService,
    required ConnectivityService connectivity,
    bool isDesktop = false,
  }) {
    final c = context.colors;
    final user = AuthService.currentUser;

    final profileRow = Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            UserAvatar(name: _username, avatarUrl: _avatarUrl, radius: 28),
            if (user != null)
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    color: c.success,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.cardSurface, width: 2.5),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_username, style: context.text.titleMedium),
              const SizedBox(height: 3),
              Text(
                user != null
                    ? (user.phone ??
                          user.email ??
                          context.t('settings.connected'))
                    : context.t('settings.not_connected'),
                style: context.text.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              _buildRoleBadge(),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Material(
          color: c.primaryContainer,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: _openEditProfile,
            customBorder: const CircleBorder(),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Icon(Icons.edit_outlined, size: 18, color: c.primary),
            ),
          ),
        ),
      ],
    );

    final syncButton = AppButton(
      label: syncService.isSyncing
          ? context.t('settings.syncing')
          : context.t('settings.sync_my_data'),
      icon: Icons.sync_rounded,
      loading: syncService.isSyncing,
      color: c.success,
      fullWidth: !isDesktop,
      onPressed: syncService.isSyncing || !connectivity.hasConnection
          ? null
          : () async {
              await SyncService.instance.syncAll();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(AppL10n.tr('settings.sync_done')),
                    backgroundColor: c.success,
                  ),
                );
              }
            },
    );

    final loginButton = AppButton(
      label: context.t('settings.login_or_signup'),
      icon: Icons.login_rounded,
      fullWidth: !isDesktop,
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      ).then((_) => _loadUsername()),
    );

    if (isDesktop) {
      return AppCard(
        key: _keyAccountCard,
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(child: profileRow),
            const SizedBox(width: 24),
            if (user != null)
              syncButton
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      context.t('settings.guest_sync_prompt'),
                      style: context.text.bodySmall,
                      textAlign: TextAlign.right,
                    ),
                    const SizedBox(height: 10),
                    loginButton,
                  ],
                ),
              ),
          ],
        ),
      );
    }

    return AppCard(
      key: _keyAccountCard,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.cardPadding),
            child: profileRow,
          ),
          if (user != null) ...[
            Divider(height: 1, color: c.divider),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 12,
              ),
              child: syncButton,
            ),
          ] else ...[
            Divider(height: 1, color: c.divider),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.cardPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('settings.guest_sync_prompt'),
                    style: context.text.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  loginButton,
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSocialCard(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppSettingsTile(
            icon: Icons.person_add_outlined,
            iconColor: c.info,
            title: context.t('settings.notif_friends'),
            subtitle: context.t('settings.notif_friends_sub'),
            trailing: Switch(
              value: _notifFriends,
              onChanged: (v) async {
                await SocialNotificationsService.setFriendNotifEnabled(v);
                if (mounted) setState(() => _notifFriends = v);
              },
            ),
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.chat_bubble_outline_rounded,
            iconColor: c.warning,
            title: context.t('settings.notif_interactions'),
            subtitle: context.t('settings.notif_interactions_sub'),
            trailing: Switch(
              value: _notifInteractions,
              onChanged: (v) async {
                await SocialNotificationsService.setInteractionNotifEnabled(v);
                if (mounted) {
                  setState(() => _notifInteractions = v);
                }
              },
            ),
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.tune_rounded,
            iconColor: c.primary,
            title: context.t('settings.reset_suggestions'),
            subtitle: context.t('settings.reset_suggestions_sub'),
            onTap: () async {
              await AdaptiveFeedService.resetAdaptivePreferences();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      AppL10n.tr('settings.reset_suggestions_done'),
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceCard({
    required BuildContext context,
    required ThemeProvider themeProvider,
    required bool isDark,
  }) {
    final c = context.colors;
    return AppCard(
      key: _keyAppearanceCard,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppSettingsTile(
            icon: isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
            iconColor: isDark ? c.primary : c.warning,
            title: context.t('settings.theme'),
            subtitle: isDark
                ? context.t('settings.theme_dark')
                : context.t('settings.theme_light'),
            trailing: Switch(
              value: isDark,
              onChanged: (val) => themeProvider.toggleTheme(
                val ? ThemeMode.dark : ThemeMode.light,
              ),
            ),
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.language_rounded,
            iconColor: c.info,
            title: context.t('settings.language'),
            subtitle: context.watch<LocaleProvider>().followSystem
                ? '${context.t('settings.language_auto')} · ${context.watch<LocaleProvider>().option.nativeName}'
                : context.watch<LocaleProvider>().option.nativeName,
            trailing: const LanguagePillSwitcher(),
          ),
        ],
      ),
    );
  }

  Widget _buildFocusCard({
    required BuildContext context,
    required ThemeProvider themeProvider,
  }) {
    final c = context.colors;
    return AppCard(
      key: _keyFocusCard,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppSettingsTile(
            icon: Icons.center_focus_strong_rounded,
            iconColor: c.info,
            title: context.t('settings.focus_mode'),
            subtitle: themeProvider.isFocusMode
                ? (themeProvider.notificationsSilenced
                      ? context.t('settings.focus_active_silenced')
                      : context.t('settings.focus_active_no_dnd'))
                : context.t('settings.focus_inactive'),
            trailing: Switch(
              value: themeProvider.isFocusMode,
              onChanged: (val) =>
                  _onFocusModeChanged(context, themeProvider, val),
            ),
          ),
          if (Platform.isAndroid &&
              themeProvider.isFocusMode &&
              !themeProvider.notificationsSilenced) ...[
            Divider(height: 1, color: c.divider),
            AppSettingsTile(
              icon: Icons.notifications_off_outlined,
              iconColor: c.warning,
              title: context.t('settings.allow_dnd'),
              subtitle: context.t('settings.allow_dnd_sub'),
              onTap: () => _openNotificationPermissionSettings(context),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlarmsCard({
    required BuildContext context,
    required ThemeProvider themeProvider,
  }) {
    final c = context.colors;
    return AppCard(
      key: _keyAlarmsCard,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppSettingsTile(
            icon: _appSoundsEnabled
                ? Icons.volume_up_rounded
                : Icons.volume_off_rounded,
            iconColor: _appSoundsEnabled ? c.primary : c.textSecondary,
            title: context.t('settings.app_sounds'),
            subtitle: context.t('settings.app_sounds_sub'),
            trailing: Switch.adaptive(
              value: _appSoundsEnabled,
              activeTrackColor: c.primary,
              onChanged: (v) async {
                setState(() => _appSoundsEnabled = v);
                await ChatSoundService.instance.setAppSoundsEnabled(v);
              },
            ),
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.alarm_rounded,
            iconColor: c.info,
            title: context.t('settings.ringtone'),
            subtitle: _getSoundDisplayName(themeProvider.alarmSound),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: c.primaryContainer,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _togglePreview(themeProvider.alarmSound),
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Icon(
                        _isPlaying && _playingSound == themeProvider.alarmSound
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                        size: 20,
                        color: c.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  Icons.chevron_right_rounded,
                  color: c.textSecondary,
                  size: 20,
                ),
              ],
            ),
            onTap: () => _showSoundSelectorDialog(context, themeProvider),
          ),
          if (Platform.isAndroid) ...[
            Divider(height: 1, color: c.divider),
            AppSettingsTile(
              icon: _batteryExempted
                  ? Icons.battery_charging_full_rounded
                  : Icons.battery_alert_rounded,
              iconColor: _batteryExempted ? c.success : c.error,
              title: context.t('settings.battery_opt'),
              subtitle: _batteryExempted
                  ? context.t('settings.battery_exempted_sub')
                  : context.t('settings.battery_blocked_sub'),
              trailing: _batteryExempted
                  ? Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: c.success.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: c.success,
                        size: 18,
                      ),
                    )
                  : AppButton(
                      label: context.t('settings.configure'),
                      variant: AppButtonVariant.tonal,
                      onPressed: () => _showBatteryOptimizationDialog(context),
                    ),
              onTap: _batteryExempted
                  ? null
                  : () => _showBatteryOptimizationDialog(context),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAboutCard(BuildContext context) {
    final c = context.colors;
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppSettingsTile(
            icon: Icons.info_outline_rounded,
            iconColor: c.info,
            title: 'Ngenou',
            subtitle: context.t('settings.version_author', {
              'version': AppUpdateService.currentVersionName,
            }),
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.system_update_rounded,
            iconColor: c.info,
            title: context.t('settings.app_update'),
            subtitle: context.t('settings.app_update_sub'),
            onTap: () =>
                AppUpdateService.checkForUpdate(context, isManual: true),
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.privacy_tip_outlined,
            iconColor: c.success,
            title: context.t('settings.privacy_title'),
            subtitle: context.t('settings.privacy_sub'),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => const PrivacyPolicyPage(initialTab: 0),
                ),
              );
            },
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.gavel_rounded,
            iconColor: c.primary,
            title: context.t('settings.terms_title'),
            subtitle: context.t('settings.terms_sub'),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => const PrivacyPolicyPage(initialTab: 1),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHelpCard(BuildContext context) {
    final c = context.colors;
    return AppCard(
      key: _keyHelpCard,
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          AppSettingsTile(
            icon: Icons.rocket_launch_rounded,
            iconColor: c.primary,
            title: context.t('settings.replay_intro'),
            subtitle: context.t('settings.replay_intro_sub'),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => OnboardingPage(
                    isReplay: true,
                    onDone: () => Navigator.pop(ctx),
                  ),
                ),
              );
            },
          ),
          if (_userRole != 'parent') ...[
            Divider(height: 1, color: c.divider),
            AppSettingsTile(
              icon: Icons.checklist_rounded,
              iconColor: c.success,
              title: context.t('settings.reset_checklist'),
              subtitle: context.t('settings.reset_checklist_sub'),
              onTap: () async {
                await FirstStepsChecklistCard.resetForCurrentUser();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(AppL10n.tr('settings.reset_checklist_done')),
                      duration: const Duration(seconds: 3),
                    ),
                  );
                }
              },
            ),
          ],
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.school_rounded,
            iconColor: c.warning,
            title: context.t('settings.reset_all_tours'),
            subtitle: context.t('settings.reset_all_tours_sub'),
            onTap: () async {
              await TutorialService.resetAll();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(AppL10n.tr('settings.reset_all_tours_done')),
                    duration: const Duration(seconds: 3),
                  ),
                );
                _startTutorial();
              }
            },
          ),
          Divider(height: 1, color: c.divider),
          AppSettingsTile(
            icon: Icons.rate_review_rounded,
            iconColor: c.warning,
            title: context.t('settings.give_feedback_full'),
            subtitle: context.t('settings.give_feedback_full_sub'),
            onTap: _openAppFeedbackSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildRoleShortcutsCard(BuildContext context) {
    final c = context.colors;
    final List<Widget> tiles = switch (_userRole) {
      'parent' => [
        AppSettingsTile(
          icon: Icons.family_restroom_rounded,
          iconColor: c.success,
          title: context.t('settings.parent_space_card_title'),
          subtitle: context.t('settings.parent_space_card_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.go('/'),
        ),
      ],
      'teacher' => [
        AppSettingsTile(
          icon: Icons.co_present_rounded,
          iconColor: c.info,
          title: context.t('settings.teacher_shortcut_space'),
          subtitle: context.t('settings.teacher_shortcut_space_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/enseignant'),
        ),
        Divider(height: 1, color: c.divider),
        AppSettingsTile(
          icon: Icons.add_circle_outline_rounded,
          iconColor: c.primary,
          title: context.t('settings.teacher_shortcut_create'),
          subtitle: context.t('settings.teacher_shortcut_create_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/course-builder'),
        ),
        Divider(height: 1, color: c.divider),
        AppSettingsTile(
          icon: Icons.public_rounded,
          iconColor: c.success,
          title: context.t('settings.shortcut_catalog'),
          subtitle: context.t('settings.shortcut_catalog_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/catalogue'),
        ),
      ],
      'admin' => [
        AppSettingsTile(
          icon: Icons.admin_panel_settings_rounded,
          iconColor: c.warning,
          title: context.t('settings.admin_shortcut_center'),
          subtitle: context.t('settings.admin_shortcut_center_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/admin'),
        ),
        Divider(height: 1, color: c.divider),
        AppSettingsTile(
          icon: Icons.co_present_rounded,
          iconColor: c.info,
          title: context.t('settings.teacher_shortcut_space'),
          subtitle: context.t('settings.teacher_shortcut_space_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/enseignant'),
        ),
        Divider(height: 1, color: c.divider),
        AppSettingsTile(
          icon: Icons.public_rounded,
          iconColor: c.success,
          title: context.t('settings.shortcut_catalog'),
          subtitle: context.t('settings.shortcut_catalog_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/catalogue'),
        ),
      ],
      _ => [
        AppSettingsTile(
          icon: Icons.trending_up_rounded,
          iconColor: c.primary,
          title: context.t('settings.student_shortcut_progress'),
          subtitle: context.t('settings.student_shortcut_progress_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/progression'),
        ),
        Divider(height: 1, color: c.divider),
        AppSettingsTile(
          icon: Icons.emoji_events_rounded,
          iconColor: c.warning,
          title: context.t('settings.student_shortcut_defis'),
          subtitle: context.t('settings.student_shortcut_defis_sub'),
          trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
          onTap: () => context.push('/defis'),
        ),
      ],
    };

    final headerLabel = switch (_userRole) {
      'parent' => context.t('settings.parent_space_section'),
      'teacher' => context.t('settings.teacher_shortcuts_title'),
      'admin' => context.t('settings.admin_shortcuts_title'),
      _ => context.t('settings.student_journey_title'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionLabel(headerLabel),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(children: tiles),
        ),
      ],
    );
  }

  Widget _buildRoleBadge() {
    final isAdmin = _userRole == 'admin';
    final isTeacher = _userRole == 'teacher';
    final isParent = _userRole == 'parent';
    final tone = isAdmin
        ? AppSemanticTone.warning
        : isTeacher
        ? AppSemanticTone.info
        : isParent
        ? AppSemanticTone.success
        : AppSemanticTone.primary;
    final icon = isAdmin
        ? Icons.admin_panel_settings_rounded
        : isTeacher
        ? Icons.cast_for_education_rounded
        : isParent
        ? Icons.family_restroom_rounded
        : Icons.school_rounded;
    final label = isAdmin
        ? context.t('settings.role_admin')
        : isTeacher
        ? context.t('settings.role_teacher')
        : isParent
        ? context.t('settings.role_parent')
        : context.t('settings.role_student_level', {'level': _schoolLevelLabel});
    return AppBadge(label: label, icon: icon, tone: tone);
  }

  Future<void> _onFocusModeChanged(
    BuildContext context,
    ThemeProvider provider,
    bool enabled,
  ) async {
    final result = await provider.toggleFocusMode(enabled);

    if (!context.mounted) return;

    if (enabled && result.needsPermission && Platform.isAndroid) {
      final grant = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(ctx.t('settings.dnd_title')),
          content: Text(ctx.t('settings.dnd_body')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.t('settings.battery_later')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ctx.t('settings.dnd_allow')),
            ),
          ],
        ),
      );

      if (grant == true && context.mounted) {
        await _openNotificationPermissionSettings(context);
      }
    } else if (result.message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message!)));
    } else if (enabled && result.notificationsBlocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppL10n.tr('settings.focus_active_toast')),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openNotificationPermissionSettings(BuildContext context) async {
    await FocusModeService.openNotificationPermissionSettings();

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppL10n.tr('settings.dnd_return_toast')),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  /// Affiche un guide adapté au constructeur pour désactiver l'optimisation
  /// batterie — chaque marque a ses propres menus cachés.
  Future<void> _showBatteryOptimizationDialog(BuildContext context) async {
    final brand = await _getDeviceBrand();
    final guide = _getBrandGuide(brand);

    if (!context.mounted) return;

    final c = context.colors;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: c.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
              child: Icon(
                Icons.battery_alert_rounded,
                color: c.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                ctx.t('settings.battery_dialog_title'),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ctx.t('settings.battery_dialog_intro', {'brand': brand}),
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              // Étape 1 : exemption Android standard
              _guideStep(
                ctx,
                '1',
                ctx.t('settings.battery_step1_title'),
                ctx.t('settings.battery_step1_body'),
                c.primary,
              ),
              if (guide != null) ...[
                const SizedBox(height: 8),
                _guideStep(
                  ctx,
                  '2',
                  guide['title']!,
                  guide['steps']!,
                  c.error,
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.t('settings.battery_later')),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.battery_charging_full_rounded, size: 18),
            label: Text(ctx.t('settings.battery_disable_cta')),
            onPressed: () async {
              Navigator.pop(ctx);
              await ScheduleNotificationService.requestBatteryOptimizationExemption();
              await Future.delayed(const Duration(milliseconds: 600));
              _checkBatteryExemption();
            },
          ),
        ],
      ),
    );
  }

  Widget _guideStep(
    BuildContext context,
    String num,
    String title,
    String content,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: color,
            child: Text(
              num,
              style: context.text.labelSmall?.copyWith(
                color: context.colors.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.titleSmall?.copyWith(color: color),
                ),
                const SizedBox(height: 4),
                Text(content, style: context.text.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<String> _getDeviceBrand() async {
    try {
      final result = await const MethodChannel(
        'com.ngenou.app/sdk_version',
      ).invokeMethod<String>('getDeviceBrand');
      return result?.toLowerCase() ?? 'android';
    } catch (_) {
      return 'android';
    }
  }

  /// Retourne un guide spécifique au constructeur, ou null si non nécessaire.
  Map<String, String>? _getBrandGuide(String brand) {
    if (brand.contains('xiaomi') ||
        brand.contains('redmi') ||
        brand.contains('poco')) {
      return {
        'title': AppL10n.tr('settings.battery_xiaomi_title'),
        'steps': AppL10n.tr('settings.battery_xiaomi_steps'),
      };
    }
    if (brand.contains('samsung')) {
      return {
        'title': AppL10n.tr('settings.battery_samsung_title'),
        'steps': AppL10n.tr('settings.battery_samsung_steps'),
      };
    }
    if (brand.contains('huawei') || brand.contains('honor')) {
      return {
        'title': AppL10n.tr('settings.battery_huawei_title'),
        'steps': AppL10n.tr('settings.battery_huawei_steps'),
      };
    }
    if (brand.contains('oppo') ||
        brand.contains('realme') ||
        brand.contains('oneplus')) {
      return {
        'title': AppL10n.tr('settings.battery_oppo_title'),
        'steps': AppL10n.tr('settings.battery_oppo_steps'),
      };
    }
    if (brand.contains('vivo')) {
      return {
        'title': AppL10n.tr('settings.battery_vivo_title'),
        'steps': AppL10n.tr('settings.battery_vivo_steps'),
      };
    }
    if (brand.contains('nokia')) {
      return {
        'title': AppL10n.tr('settings.battery_nokia_title'),
        'steps': AppL10n.tr('settings.battery_nokia_steps'),
      };
    }
    // Autres marques : guide générique
    return {
      'title': AppL10n.tr('settings.battery_generic_title'),
      'steps': AppL10n.tr('settings.battery_generic_steps'),
    };
  }

  Future<void> _openAppFeedbackSheet() async {
    int rating = 5;
    String category = 'general';
    final commentCtrl = TextEditingController();
    bool submitting = false;

    final categories = {
      'general': context.tRead('settings.fb_cat_general'),
      'ui_ux': context.tRead('settings.fb_cat_ui'),
      'feature': context.tRead('settings.fb_cat_feature'),
      'bug': context.tRead('settings.fb_cat_bug'),
      'performance': context.tRead('settings.fb_cat_perf'),
    };

    String ratingLabel(int r) => switch (r) {
      1 => AppL10n.tr('settings.fb_rate_1'),
      2 => AppL10n.tr('settings.fb_rate_2'),
      3 => AppL10n.tr('settings.fb_rate_3'),
      4 => AppL10n.tr('settings.fb_rate_4'),
      _ => AppL10n.tr('settings.fb_rate_5'),
    };

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final c = ctx.colors;
          return AppBottomSheet(
            title: ctx.t('settings.fb_title'),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.lg,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ctx.t('settings.fb_subtitle'),
                    style: ctx.text.bodyMedium,
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (idx) {
                            final star = idx + 1;
                            return IconButton(
                              onPressed: () =>
                                  setSheetState(() => rating = star),
                              icon: Icon(
                                star <= rating
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 38,
                                color: c.warning,
                              ),
                            );
                          }),
                        ),
                        Text(
                          ratingLabel(rating),
                          style: ctx.text.titleSmall?.copyWith(
                            color: c.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(ctx.t('settings.fb_category'), style: ctx.text.titleSmall),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: categories.entries.map((e) {
                      return AppChip(
                        label: e.value,
                        selected: category == e.key,
                        onTap: () => setSheetState(() => category = e.key),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: commentCtrl,
                    minLines: 3,
                    maxLines: 5,
                    labelText: ctx.t('settings.fb_comment_label'),
                    hintText: ctx.t('settings.fb_comment_hint'),
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    label: submitting
                        ? ctx.t('settings.fb_sending')
                        : ctx.t('settings.fb_send'),
                    icon: Icons.send_rounded,
                    loading: submitting,
                    fullWidth: true,
                    onPressed: submitting
                        ? null
                        : () async {
                            setSheetState(() => submitting = true);
                            try {
                              await AppFeedbackService.submitFeedback(
                                rating: rating,
                                category: category,
                                comment: commentCtrl.text,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      AppL10n.tr('settings.fb_sent'),
                                    ),
                                  ),
                                );
                              }
                            } catch (e) {
                              setSheetState(() => submitting = false);
                              if (ctx.mounted) {
                                ScaffoldMessenger.of(
                                  ctx,
                                ).showSnackBar(SnackBar(content: Text('$e')));
                              }
                            }
                          },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    commentCtrl.dispose();
  }
}
