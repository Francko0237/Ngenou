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
import '../../core/providers/theme_provider.dart';
import '../../core/providers/schedule_provider.dart';
import '../../core/widgets/language_switcher.dart';
import '../../core/services/focus_mode_service.dart';
import '../../core/services/schedule_notification_service.dart';
import '../../core/services/adaptive_feed_service.dart';
import '../../core/services/app_feedback_service.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/social_notifications_service.dart';
import '../../core/services/social_profile_service.dart';
import '../../core/services/sync_service.dart';
import '../../core/services/connectivity_service.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/login_page.dart';
import '../admin/app_feedback_admin_page.dart';
import '../admin/media_sources_admin_page.dart';
import '../admin/teacher_requests_admin_page.dart';
import '../splash/onboarding_page.dart';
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
  String _schoolLevel = 'secondaire';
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
    _avatarUrl = AuthService.cachedAvatarUrl;
  }

  // ── Clés pour le tutoriel interactif des paramètres ─────────────────────────
  final GlobalKey _keyAccountCard = GlobalKey();
  final GlobalKey _keyAppearanceCard = GlobalKey();
  final GlobalKey _keyFocusCard = GlobalKey();
  final GlobalKey _keyAlarmsCard = GlobalKey();
  final GlobalKey _keyHelpCard = GlobalKey();
  final GlobalKey _keyGuideBtn = GlobalKey();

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
        category: 'PROFIL & COMPTE',
        icon: Icons.account_circle_rounded,
        title: 'Gère ton compte & profil',
        description:
            'Retrouve ton profil, ton niveau scolaire et le statut de synchronisation cloud Supabase pour ne jamais perdre tes données.',
        highlights: const [
          'Niveau scolaire',
          'Modifier le profil',
          'Synchronisation Supabase',
        ],
      ),
      TutorialStep(
        targetKey: _keyAppearanceCard,
        spotShape: SpotShape.roundedRect,
        spotRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        category: 'APPARENCE',
        icon: Icons.palette_rounded,
        title: 'Choisis ton thème',
        description:
            'Bascule instantanément entre le mode sombre et le mode clair pour un confort visuel adapté à tes conditions de révision.',
        highlights: const ['Mode sombre', 'Mode clair', 'Confort visuel'],
      ),
      TutorialStep(
        targetKey: _keyFocusCard,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(8),
        category: 'CONCENTRATION',
        icon: Icons.center_focus_strong_rounded,
        title: 'Mode Focus sans distractions',
        description:
            'Active le Mode Focus pour neutraliser les notifications et rester concentré à 100% sur ton apprentissage.',
        highlights: const ['Mode Focus', 'Ne pas déranger', 'Zéro distraction'],
      ),
      TutorialStep(
        targetKey: _keyAlarmsCard,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(8),
        category: 'ALARMES & RAPPELS',
        icon: Icons.alarm_rounded,
        title: 'Personnalise tes sonneries',
        description:
            'Choisis le son qui te réveille pour tes cours : mélodies intégrées ou fichiers MP3/WAV personnalisés avec aperçu audio.',
        highlights: const [
          'Sonneries personnalisées',
          'Aperçu audio',
          'Rappels réguliers',
        ],
      ),
      TutorialStep(
        targetKey: _keyHelpCard,
        spotShape: SpotShape.roundedRect,
        spotRadius: 20,
        padding: const EdgeInsets.all(8),
        category: 'AIDE & DÉCOUVERTE',
        icon: Icons.explore_rounded,
        title: 'Guides & visites guidées',
        description:
            'Revois l\'introduction de Ngenou, réinitialise la checklist des premiers pas ou relance les tutoriels guidés de toute l\'application.',
        highlights: const [
          'Revoir l\'introduction',
          'Réinitialiser checklist',
          'Relancer visites guidées',
        ],
      ),
    ];
  }

  String get _schoolLevelLabel {
    switch (_schoolLevel) {
      case 'primaire':
        return 'Primaire';
      case 'secondaire':
        return 'Secondaire (6e - Tle)';
      case 'superieur':
        return 'Supérieur';
      default:
        return 'Secondaire';
    }
  }

  Future<void> _loadUsername() async {
    final name = await AuthService.getUsername();
    final role = await AuthService.getUserRole();
    final level = await AuthService.getSchoolLevel();
    final nf = await SocialNotificationsService.isFriendNotifEnabled();
    final ni = await SocialNotificationsService.isInteractionNotifEnabled();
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
        _notifFriends = nf;
        _notifInteractions = ni;
        _avatarUrl = resolvedUrl;
      });
    }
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
        title: const Text('Se déconnecter ?'),
        content: const Text(
          'Vos données locales seront effacées. Elles seront restaurées à la prochaine connexion.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: c.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Déconnecter'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await AuthService.signOut();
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
            const Expanded(child: Text('Supprimer définitivement le compte ?')),
          ],
        ),
        content: const Text(
          'Attention : Cette action effacera immédiatement et définitivement toutes vos données d\'apprentissage (historique du tuteur IA, progression, cours et codes) de votre appareil et de nos serveurs.\n\nCette opération est IRRÉVERSIBLE.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: c.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Oui, continuer'),
          ),
        ],
      ),
    );

    if (confirmFirst != true || !mounted) return;

    final confirmFinal = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dernière confirmation'),
        content: const Text(
          'Êtes-vous absolument certain ? Toutes vos données seront perdues et ne pourront jamais être récupérées.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abandonner'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.error,
              foregroundColor: c.onPrimary,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Supprimer pour toujours'),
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
        await _loadUsername();
        if (mounted) {
          Navigator.of(context, rootNavigator: true).pop(); // dismiss loading
          context.go('/login');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Votre compte et toutes vos données ont été définitivement supprimés.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          Navigator.of(context, rootNavigator: true).pop(); // dismiss loading
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Erreur lors de la suppression : $e'),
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
              const SnackBar(
                content: Text(
                  'Fichier audio introuvable. Sélectionnez un autre son.',
                ),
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
          SnackBar(content: Text('Impossible de lire ce fichier audio : $e')),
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
              const SnackBar(
                content: Text('Le fichier sélectionné est inaccessible.'),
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
              const SnackBar(
                content: Text('Erreur lors de la copie du fichier audio.'),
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
                  'Sonnerie définie : ${path_helper.basename(savedFile.path)}',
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
            content: Text('Impossible de charger ce fichier audio : $e'),
          ),
        );
      }
    }
  }

  String _getSoundDisplayName(String soundPath) {
    if (soundPath == 'alarm_classic') return 'Classique (Bip bip)';
    if (soundPath == 'alarm_digital') return 'Numérique (Rapide)';
    if (soundPath == 'alarm_gentle') return 'Doux (Mélodie)';
    if (soundPath == 'system') return 'Sonnerie système par défaut';
    if (soundPath.startsWith('/') || soundPath.startsWith('file://')) {
      return 'Perso : ${path_helper.basename(soundPath)}';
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
              title: 'Choisir une sonnerie',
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
                        '🔔 Classique (Bip bip)',
                        setSheetState,
                      ),
                      _buildSoundOption(
                        ctx,
                        'alarm_digital',
                        '⚡ Numérique (Rapide)',
                        setSheetState,
                      ),
                      _buildSoundOption(
                        ctx,
                        'alarm_gentle',
                        '🍃 Doux (Mélodie)',
                        setSheetState,
                      ),
                      _buildSoundOption(
                        ctx,
                        'system',
                        '🎵 Par défaut du système',
                        setSheetState,
                      ),
                      Divider(height: 1, color: c.divider),
                      ListTile(
                        leading: Icon(
                          Icons.file_open_rounded,
                          color: c.primary,
                        ),
                        title: const Text('Choisir un fichier (.mp3, .wav)...'),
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
            title: Text('Paramètres', style: context.text.headlineMedium),
            centerTitle: false,
            actions: [
              IconButton(
                key: _keyGuideBtn,
                tooltip: 'Visite guidée des paramètres',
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
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppBreakpoints.feedMaxWidth,
              ),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  context.isDesktop ? AppSpacing.lg : AppSpacing.md,
                  AppSpacing.md,
                  context.isDesktop ? AppSpacing.lg : AppSpacing.md,
                  48,
                ),
                children: [
                  const AppSectionLabel('Compte'),
                  AppCard(
                    key: _keyAccountCard,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(
                            AppSpacing.cardPadding,
                          ),
                          child: Row(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  UserAvatar(
                                    name: _username,
                                    avatarUrl: _avatarUrl,
                                    radius: 28,
                                  ),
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
                                          border: Border.all(
                                            color: c.cardSurface,
                                            width: 2.5,
                                          ),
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
                                    Text(
                                      _username,
                                      style: context.text.titleMedium,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      user != null
                                          ? (user.phone ??
                                                user.email ??
                                                'Connecté')
                                          : 'Non connecté',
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
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: c.primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (user != null) ...[
                          Divider(height: 1, color: c.divider),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 12,
                            ),
                            child: AppButton(
                              label: syncService.isSyncing
                                  ? 'Synchronisation en cours...'
                                  : 'Synchroniser mes données',
                              icon: Icons.sync_rounded,
                              loading: syncService.isSyncing,
                              color: c.success,
                              fullWidth: true,
                              onPressed:
                                  syncService.isSyncing ||
                                      !connectivity.hasConnection
                                  ? null
                                  : () async {
                                      await SyncService.instance.syncAll();
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: const Text(
                                              'Synchronisation terminée !',
                                            ),
                                            backgroundColor: c.success,
                                          ),
                                        );
                                      }
                                    },
                            ),
                          ),
                        ] else ...[
                          Divider(height: 1, color: c.divider),
                          Padding(
                            padding: const EdgeInsets.all(
                              AppSpacing.cardPadding,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Créez un compte pour synchroniser vos cours et votre progression.',
                                  style: context.text.bodyMedium,
                                ),
                                const SizedBox(height: 14),
                                AppButton(
                                  label: 'Se connecter / Créer un compte',
                                  icon: Icons.login_rounded,
                                  fullWidth: true,
                                  onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const LoginPage(),
                                    ),
                                  ).then((_) => _loadUsername()),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (user != null) ...[
                    const SizedBox(height: 20),
                    const AppSectionLabel('Préférences sociales & Focus'),
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          AppSettingsTile(
                            icon: Icons.person_add_outlined,
                            iconColor: c.info,
                            title: 'Alertes demandes d\'amitié',
                            subtitle: 'Être notifié des nouvelles demandes',
                            trailing: Switch(
                              value: _notifFriends,
                              onChanged: (v) async {
                                await SocialNotificationsService.setFriendNotifEnabled(
                                  v,
                                );
                                if (mounted) setState(() => _notifFriends = v);
                              },
                            ),
                          ),
                          Divider(height: 1, color: c.divider),
                          AppSettingsTile(
                            icon: Icons.chat_bubble_outline_rounded,
                            iconColor: c.warning,
                            title: 'Alertes commentaires & réactions',
                            subtitle: 'Être notifié des échanges sur vos posts',
                            trailing: Switch(
                              value: _notifInteractions,
                              onChanged: (v) async {
                                await SocialNotificationsService.setInteractionNotifEnabled(
                                  v,
                                );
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
                            title: 'Réinitialiser mes suggestions',
                            subtitle:
                                'Remettre à zéro les thèmes masqués et affinités',
                            onTap: () async {
                              await AdaptiveFeedService.resetAdaptivePreferences();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Préférences d\'adaptation réinitialisées !',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_userRole == 'admin') ...[
                    const SizedBox(height: 20),
                    const AppSectionLabel('Administration'),
                    AppCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          AppSettingsTile(
                            icon: Icons.admin_panel_settings_rounded,
                            iconColor: c.warning,
                            title: 'Validation des enseignants',
                            subtitle: 'Examiner les demandes et justificatifs',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (ctx) =>
                                      const TeacherRequestsAdminPage(),
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, color: c.divider),
                          AppSettingsTile(
                            icon: Icons.newspaper_rounded,
                            iconColor: c.success,
                            title: 'Sources Médias & Curation',
                            subtitle: 'Gérer les médias partenaires et fiches',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (ctx) =>
                                      const MediaSourcesAdminPage(),
                                ),
                              );
                            },
                          ),
                          Divider(height: 1, color: c.divider),
                          AppSettingsTile(
                            icon: Icons.star_rate_rounded,
                            iconColor: c.warning,
                            title: 'Avis & Satisfaction utilisateurs',
                            subtitle: 'Consulter les notes et suggestions reçues',
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (ctx) =>
                                      const AppFeedbackAdminPage(),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  AppSectionLabel(context.t('settings.section_appearance')),
                  AppCard(
                    key: _keyAppearanceCard,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        AppSettingsTile(
                          icon: isDark
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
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
                          subtitle: context.isEn
                              ? context.t('settings.language_subtitle_en')
                              : context.t('settings.language_subtitle_fr'),
                          trailing: const LanguagePillSwitcher(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  AppSectionLabel(context.t('settings.section_focus')),
                  AppCard(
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
                            onChanged: (val) => _onFocusModeChanged(
                              context,
                              themeProvider,
                              val,
                            ),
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
                            onTap: () =>
                                _openNotificationPermissionSettings(context),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const AppSectionLabel('Alarmes'),
                  AppCard(
                    key: _keyAlarmsCard,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        AppSettingsTile(
                          icon: Icons.alarm_rounded,
                          iconColor: c.info,
                          title: 'Sonnerie',
                          subtitle: _getSoundDisplayName(
                            themeProvider.alarmSound,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Material(
                                color: c.primaryContainer,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () => _togglePreview(
                                    themeProvider.alarmSound,
                                  ),
                                  child: SizedBox(
                                    width: 34,
                                    height: 34,
                                    child: Icon(
                                      _isPlaying &&
                                              _playingSound ==
                                                  themeProvider.alarmSound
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
                          onTap: () =>
                              _showSoundSelectorDialog(context, themeProvider),
                        ),
                        if (Platform.isAndroid) ...[
                          Divider(height: 1, color: c.divider),
                          AppSettingsTile(
                            icon: _batteryExempted
                                ? Icons.battery_charging_full_rounded
                                : Icons.battery_alert_rounded,
                            iconColor: _batteryExempted ? c.success : c.error,
                            title: 'Optimisation batterie',
                            subtitle: _batteryExempted
                                ? 'Non bloquée par la batterie ✓'
                                : 'Désactiver pour que les alarmes sonnent',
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
                                    label: 'Configurer',
                                    variant: AppButtonVariant.tonal,
                                    onPressed: () =>
                                        _showBatteryOptimizationDialog(context),
                                  ),
                            onTap: _batteryExempted
                                ? null
                                : () => _showBatteryOptimizationDialog(context),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const AppSectionLabel('À propos & Légal'),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        AppSettingsTile(
                          icon: Icons.info_outline_rounded,
                          iconColor: c.info,
                          title: 'Ngenou',
                          subtitle:
                              'Version ${AppUpdateService.currentVersionName} • Par Yamga Mokube Franck Daniel',
                        ),
                        Divider(height: 1, color: c.divider),
                        AppSettingsTile(
                          icon: Icons.system_update_rounded,
                          iconColor: c.info,
                          title: 'Mise à jour de l\'application',
                          subtitle: 'Vérifier les nouvelles versions',
                          onTap: () => AppUpdateService.checkForUpdate(
                            context,
                            isManual: true,
                          ),
                        ),
                        Divider(height: 1, color: c.divider),
                        AppSettingsTile(
                          icon: Icons.privacy_tip_outlined,
                          iconColor: c.success,
                          title: 'Politique de Confidentialité',
                          subtitle: 'Traitement des données, IA, RGPD & Stores',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (ctx) =>
                                    const PrivacyPolicyPage(initialTab: 0),
                              ),
                            );
                          },
                        ),
                        Divider(height: 1, color: c.divider),
                        AppSettingsTile(
                          icon: Icons.gavel_rounded,
                          iconColor: c.primary,
                          title: "Conditions Générales d'Utilisation (CGU)",
                          subtitle:
                              "Règles d'utilisation du tuteur et services Ngenou",
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (ctx) =>
                                    const PrivacyPolicyPage(initialTab: 1),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const AppSectionLabel('Aide & Découverte'),
                  AppCard(
                    key: _keyHelpCard,
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        AppSettingsTile(
                          icon: Icons.rocket_launch_rounded,
                          iconColor: c.primary,
                          title: "Revoir l'introduction",
                          subtitle:
                              "Relancer la visite guidée et les conseils Ngenou",
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (ctx) => OnboardingPage(
                                  onDone: () => Navigator.pop(ctx),
                                ),
                              ),
                            );
                          },
                        ),
                        Divider(height: 1, color: c.divider),
                        AppSettingsTile(
                          icon: Icons.checklist_rounded,
                          iconColor: c.success,
                          title: "Réinitialiser la checklist 'Premiers pas'",
                          subtitle:
                              "Réafficher la carte des objectifs sur le tableau de bord",
                          onTap: () async {
                            final prefs = await SharedPreferences.getInstance();
                            await prefs.remove(
                              'ngenou_first_steps_dismissed_v1',
                            );
                            await prefs.remove(
                              'ngenou_first_steps_chat_visited',
                            );
                            await prefs.remove(
                              'ngenou_first_steps_progression_visited',
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    "Checklist 'Premiers pas' réinitialisée sur votre tableau de bord !",
                                  ),
                                  duration: Duration(seconds: 3),
                                ),
                              );
                            }
                          },
                        ),
                        Divider(height: 1, color: c.divider),
                        AppSettingsTile(
                          icon: Icons.school_rounded,
                          iconColor: c.warning,
                          title: "Relancer toutes les visites guidées",
                          subtitle:
                              "Réactiver les bulles d'aide interactives sur tous les écrans",
                          onTap: () async {
                            await TutorialService.resetAll();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    "Toutes les visites guidées ont été réinitialisées !",
                                  ),
                                  duration: Duration(seconds: 3),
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
                          title: "Donner mon avis sur l'application",
                          subtitle:
                              "Notez Ngenou et partagez vos idées d'amélioration",
                          onTap: _openAppFeedbackSheet,
                        ),
                      ],
                    ),
                  ),
                  if (user != null) ...[
                    const SizedBox(height: 32),
                    AppButton(
                      label: 'Se déconnecter',
                      icon: Icons.logout_rounded,
                      color: c.error,
                      fullWidth: true,
                      onPressed: _handleLogout,
                    ),
                    const SizedBox(height: 14),
                    AppButton(
                      label: 'Supprimer définitivement mon compte',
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

  Widget _buildRoleBadge() {
    final isAdmin = _userRole == 'admin';
    final isTeacher = _userRole == 'teacher';
    final tone = isAdmin
        ? AppSemanticTone.warning
        : isTeacher
        ? AppSemanticTone.info
        : AppSemanticTone.primary;
    final icon = isAdmin
        ? Icons.admin_panel_settings_rounded
        : isTeacher
        ? Icons.cast_for_education_rounded
        : Icons.school_rounded;
    final label = isAdmin
        ? 'Admin'
        : isTeacher
        ? 'Enseignant'
        : 'Élève • $_schoolLevelLabel';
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
          title: const Text('Silence des notifications'),
          content: const Text(
            'Pour bloquer WhatsApp, Facebook et les autres distractions, '
            'autorisez Ngenou à gérer le mode « Ne pas déranger ».\n\n'
            'Votre réglage précédent sera restauré à la désactivation du mode Focus.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Plus tard'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Autoriser'),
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
        const SnackBar(
          content: Text('Mode Focus actif — notifications silencieuses'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openNotificationPermissionSettings(BuildContext context) async {
    await FocusModeService.openNotificationPermissionSettings();

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Activez Ngenou dans les paramètres, puis revenez dans l\'app.',
        ),
        duration: Duration(seconds: 4),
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
            const Expanded(
              child: Text(
                'Alarmes bloquées ?',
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
                'Ton téléphone ($brand) peut bloquer les alarmes pour économiser la batterie.',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 14),
              // Étape 1 : exemption Android standard
              _guideStep(
                ctx,
                '1',
                'Exemption Android',
                'Appuie sur "Désactiver l\'optimisation" ci-dessous pour que Android autorise les alarmes en veille.',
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
            child: const Text('Plus tard'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.battery_charging_full_rounded, size: 18),
            label: const Text('Désactiver l\'optimisation'),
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
        'title': 'Xiaomi / MIUI — Autostart',
        'steps':
            'Paramètres → Applications → Ngenou → Autostart : Activer.\n'
            'Paramètres → Batterie → Économiseur de batterie → Ngenou → Sans restriction.',
      };
    }
    if (brand.contains('samsung')) {
      return {
        'title': 'Samsung — Gestion batterie',
        'steps':
            'Paramètres → Applications → Ngenou → Batterie → Sans restriction.\n'
            'Ou : Paramètres → Maintenance de l\'appareil → Batterie → Ngenou → Sans restriction.',
      };
    }
    if (brand.contains('huawei') || brand.contains('honor')) {
      return {
        'title': 'Huawei / Honor — Lancement appli',
        'steps':
            'Paramètres → Applications → Ngenou → Lancement appli : Désactiver la gestion automatique, puis activer Exécution en arrière-plan + Démarrage automatique.',
      };
    }
    if (brand.contains('oppo') ||
        brand.contains('realme') ||
        brand.contains('oneplus')) {
      return {
        'title': 'OPPO / Realme / OnePlus',
        'steps':
            'Paramètres → Gestion applis → Ngenou → Consommation batterie → Ne pas restreindre.\n'
            'Aussi : Paramètres → Batterie → Optimisation batterie → Ngenou → Non optimisé.',
      };
    }
    if (brand.contains('vivo')) {
      return {
        'title': 'Vivo — Accès arrière-plan',
        'steps':
            'Paramètres iManager → Gestionnaire appli → Consommation batterie → Ngenou → Autoriser l\'exécution en arrière-plan.',
      };
    }
    if (brand.contains('nokia')) {
      return {
        'title': 'Nokia — Économie batterie',
        'steps':
            'Paramètres → Applications → Ngenou → Batterie → Non restreint.',
      };
    }
    // Autres marques : guide générique
    return {
      'title': 'Réglage manuel recommandé',
      'steps':
          'Paramètres → Applications → Ngenou → Batterie → Sélectionner "Sans restriction" ou "Non optimisé".',
    };
  }

  Future<void> _openAppFeedbackSheet() async {
    int rating = 5;
    String category = 'general';
    final commentCtrl = TextEditingController();
    bool submitting = false;

    const categories = {
      'general': 'Général',
      'ui_ux': 'Design & UX',
      'feature': 'Nouvelle idée',
      'bug': 'Bug',
      'performance': 'Performance',
    };

    String ratingLabel(int r) => switch (r) {
      1 => 'Très insatisfait',
      2 => 'Peut mieux faire',
      3 => 'Correct',
      4 => 'Très bien',
      _ => 'Excellent !',
    };

    await showAppModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final c = ctx.colors;
          return AppBottomSheet(
            title: 'Votre avis compte !',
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
                    'Notez votre expérience et proposez des améliorations pour Ngenou.',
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
                  Text('Catégorie', style: ctx.text.titleSmall),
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
                    labelText: 'Votre commentaire ou suggestion',
                    hintText:
                        'Dites-nous ce que vous aimez ou ce que nous pouvons améliorer...',
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    label: submitting ? 'Envoi en cours...' : 'Envoyer mon avis',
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
                                  const SnackBar(
                                    content: Text(
                                      'Merci pour votre avis ! Il a bien été transmis à l\'équipe.',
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
