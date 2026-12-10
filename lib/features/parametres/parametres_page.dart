import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as path_helper;
import 'package:path_provider/path_provider.dart';
import '../../core/providers/theme_provider.dart';
import '../../core/providers/schedule_provider.dart';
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
import '../../core/widgets/tutorial_overlay.dart';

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
    // Lire l'avatar depuis profiles Supabase et mettre en cache local
    final publicFields = await SocialProfileService.getMyPublicFields();
    final dbUrl = publicFields['avatar_url'] as String?;
    // Google / userMetadata prime si déjà renseigné, sinon profil Supabase
    final metaUrl = AuthService.cachedAvatarUrl;
    final resolvedUrl = (metaUrl != null && metaUrl.trim().isNotEmpty)
        ? metaUrl
        : (dbUrl != null && dbUrl.trim().isNotEmpty ? dbUrl : null);
    if (resolvedUrl != null) await AuthService.cacheAvatarUrl(resolvedUrl);
    if (mounted) {
      setState(() {
        _username = name;
        _userRole = role;
        _schoolLevel = level ?? 'secondaire';
        _notifFriends = nf;
        _notifInteractions = ni;
        if (resolvedUrl != null && resolvedUrl.trim().isNotEmpty) {
          _avatarUrl = resolvedUrl.trim();
        }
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
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Se déconnecter ?',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        content: const Text(
          'Vos données locales seront effacées. Elles seront restaurées à la prochaine connexion.',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE74C3C),
              foregroundColor: Colors.white,
            ),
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
    final confirmFirst = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFE74C3C),
              size: 28,
            ),
            SizedBox(width: 10),
            Expanded(child: Text('Supprimer définitivement le compte ?')),
          ],
        ),
        content: const Text(
          'Attention : Cette action effacera immédiatement et définitivement toutes vos données d\'apprentissage (historique du tuteur IA, progression, cours et codes) de votre appareil et de nos serveurs.\n\nCette opération est IRRÉVERSIBLE.',
          style: TextStyle(height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE74C3C),
              foregroundColor: Colors.white,
            ),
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
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Abandonner'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC0392B),
              foregroundColor: Colors.white,
            ),
            child: const Text('Supprimer pour toujours'),
          ),
        ],
      ),
    );

    if (confirmFinal == true && mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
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
              behavior: SnackBarBehavior.floating,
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
              backgroundColor: Colors.red,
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
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Sonnerie définie : ${path_helper.basename(savedFile.path)}',
              ),
            ),
          );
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

  void _showSoundSelectorDialog(
    BuildContext context,
    ThemeProvider themeProvider,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final currentSound = themeProvider.alarmSound;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: const Text(
                'Choisir une sonnerie',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildSoundOption(
                      ctx,
                      themeProvider,
                      'alarm_classic',
                      '🔔 Classique (Bip bip)',
                      currentSound,
                      setDialogState,
                    ),
                    _buildSoundOption(
                      ctx,
                      themeProvider,
                      'alarm_digital',
                      '⚡ Numérique (Rapide)',
                      currentSound,
                      setDialogState,
                    ),
                    _buildSoundOption(
                      ctx,
                      themeProvider,
                      'alarm_gentle',
                      '🍃 Doux (Mélodie)',
                      currentSound,
                      setDialogState,
                    ),
                    _buildSoundOption(
                      ctx,
                      themeProvider,
                      'system',
                      '🎵 Par défaut du système',
                      currentSound,
                      setDialogState,
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.file_open_rounded),
                      title: const Text('Choisir un fichier (.mp3, .wav)...'),
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickCustomSound(themeProvider);
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    _audioPlayer.stop();
                    setState(() {
                      _isPlaying = false;
                      _playingSound = null;
                    });
                    Navigator.pop(ctx);
                  },
                  child: const Text('Fermer'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSoundOption(
    BuildContext dialogContext,
    ThemeProvider themeProvider,
    String value,
    String label,
    String currentValue,
    StateSetter setDialogState,
  ) {
    final isOptionPlaying = _isPlaying && _playingSound == value;
    return RadioListTile<String>(
      title: Text(label),
      value: value,
      groupValue: currentValue,
      secondary: IconButton(
        icon: Icon(
          isOptionPlaying
              ? Icons.stop_circle_outlined
              : Icons.play_circle_outline,
          color: Theme.of(dialogContext).primaryColor,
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
      onChanged: (val) async {
        if (val != null) {
          await themeProvider.setAlarmSound(val);
          if (dialogContext.mounted) {
            final scheduleProvider = dialogContext.read<ScheduleProvider>();
            await scheduleProvider.rescheduleAllTasks();
          }
          Navigator.pop(dialogContext);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final syncService = context.watch<SyncService>();
    final connectivity = context.watch<ConnectivityService>();
    final user = AuthService.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;

    final bgColor = isDark ? const Color(0xFF0E0E12) : const Color(0xFFF4F5F7);
    final cardColor = isDark ? const Color(0xFF1A1A20) : Colors.white;
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.07)
        : Colors.black.withValues(alpha: 0.06);
    final textSecondary = isDark
        ? Colors.white.withValues(alpha: 0.5)
        : Colors.black.withValues(alpha: 0.45);

    return Stack(
      children: [
        Scaffold(
          backgroundColor: bgColor,
          appBar: AppBar(
            backgroundColor: bgColor,
            elevation: 0,
            scrolledUnderElevation: 0,
            surfaceTintColor: Colors.transparent,
            titleSpacing: 20,
            title: Text(
              'Paramètres',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 22,
                letterSpacing: -0.3,
                color: isDark ? Colors.white : const Color(0xFF15151C),
              ),
            ),
            centerTitle: false,
            actions: [
              IconButton(
                key: _keyGuideBtn,
                tooltip: 'Visite guidée des paramètres',
                icon: const Icon(Icons.lightbulb_outline_rounded, size: 22),
                onPressed: _startTutorial,
              ),
              const SizedBox(width: 8),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: dividerColor),
            ),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(
                padding: EdgeInsets.symmetric(
                  horizontal: MediaQuery.of(context).size.width > 600 ? 24 : 16,
                  vertical: 16,
                ),
                children: [
                  _sectionLabel('Compte', isDark),
                  _card(
                    key: _keyAccountCard,
                    isDark: isDark,
                    cardColor: cardColor,
                    dividerColor: dividerColor,
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: _avatarUrl == null
                                          ? LinearGradient(
                                              colors: [
                                                primary,
                                                primary.withValues(alpha: 0.65),
                                              ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            )
                                          : null,
                                      boxShadow: [
                                        BoxShadow(
                                          color: primary.withValues(
                                            alpha: 0.35,
                                          ),
                                          blurRadius: 14,
                                          offset: const Offset(0, 6),
                                        ),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: _avatarUrl != null
                                        ? ClipOval(
                                            child: Image.network(
                                              _avatarUrl!,
                                              width: 56,
                                              height: 56,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  _avatarFallback(primary),
                                            ),
                                          )
                                        : _avatarFallback(primary),
                                  ),
                                  if (user != null)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        width: 15,
                                        height: 15,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF2ECC71),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: cardColor,
                                            width: 2.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _username,
                                      style: TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.2,
                                        color: isDark
                                            ? Colors.white
                                            : const Color(0xFF15151C),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      user != null
                                          ? (user.phone ??
                                                user.email ??
                                                'Connecté')
                                          : 'Non connecté',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w500,
                                        color: textSecondary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            (_userRole == 'admin'
                                                    ? const Color(0xFFE67E22)
                                                    : _userRole == 'teacher'
                                                    ? const Color(0xFF9B59B6)
                                                    : primary)
                                                .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                          color:
                                              (_userRole == 'admin'
                                                      ? const Color(0xFFE67E22)
                                                      : _userRole == 'teacher'
                                                      ? const Color(0xFF9B59B6)
                                                      : primary)
                                                  .withValues(alpha: 0.25),
                                          width: 0.8,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _userRole == 'admin'
                                                ? Icons
                                                      .admin_panel_settings_rounded
                                                : _userRole == 'teacher'
                                                ? Icons
                                                      .cast_for_education_rounded
                                                : Icons.school_rounded,
                                            size: 12,
                                            color: _userRole == 'admin'
                                                ? const Color(0xFFE67E22)
                                                : _userRole == 'teacher'
                                                ? const Color(0xFF9B59B6)
                                                : primary,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            _userRole == 'admin'
                                                ? 'Admin'
                                                : _userRole == 'teacher'
                                                ? 'Enseignant'
                                                : 'Élève • $_schoolLevelLabel',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: _userRole == 'admin'
                                                  ? const Color(0xFFE67E22)
                                                  : _userRole == 'teacher'
                                                  ? const Color(0xFF9B59B6)
                                                  : primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Material(
                                color: primary.withValues(alpha: 0.1),
                                shape: const CircleBorder(),
                                child: InkWell(
                                  onTap: _openEditProfile,
                                  customBorder: const CircleBorder(),
                                  child: Padding(
                                    padding: const EdgeInsets.all(9),
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: primary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        if (user != null) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              child: _actionButton(
                                label: syncService.isSyncing
                                    ? 'Synchronisation en cours...'
                                    : 'Synchroniser mes données',
                                icon: syncService.isSyncing
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.sync_rounded,
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                color: const Color(0xFF2ECC71),
                                onPressed:
                                    syncService.isSyncing ||
                                        !connectivity.hasConnection
                                    ? null
                                    : () async {
                                        await SyncService.instance.syncAll();
                                        if (mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Synchronisation terminée !',
                                              ),
                                              backgroundColor: Color(
                                                0xFF2ECC71,
                                              ),
                                            ),
                                          );
                                        }
                                      },
                              ),
                            ),
                          ),
                        ] else ...[
                          Divider(height: 1, color: dividerColor),
                          Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Créez un compte pour synchroniser vos cours et votre progression.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: textSecondary,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                SizedBox(
                                  width: double.infinity,
                                  child: _actionButton(
                                    label: 'Se connecter / Créer un compte',
                                    icon: const Icon(
                                      Icons.login_rounded,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    color: primary,
                                    onPressed: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const LoginPage(),
                                      ),
                                    ).then((_) => _loadUsername()),
                                  ),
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
                    _sectionLabel('Préférences sociales & Focus', isDark),
                    _card(
                      isDark: isDark,
                      cardColor: cardColor,
                      dividerColor: dividerColor,
                      child: Column(
                        children: [
                          _settingsTile(
                            icon: Icons.person_add_outlined,
                            iconColor: const Color(0xFF9B59B6),
                            title: 'Alertes demandes d\'amitié',
                            subtitle: 'Être notifié des nouvelles demandes',
                            isDark: isDark,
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
                          Divider(height: 1, color: dividerColor),
                          _settingsTile(
                            icon: Icons.chat_bubble_outline_rounded,
                            iconColor: const Color(0xFFE67E22),
                            title: 'Alertes commentaires & réactions',
                            subtitle: 'Être notifié des échanges sur vos posts',
                            isDark: isDark,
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
                          Divider(height: 1, color: dividerColor),
                          _settingsTile(
                            icon: Icons.tune_rounded,
                            iconColor: const Color(0xFF3498DB),
                            title: 'Réinitialiser mes suggestions',
                            subtitle:
                                'Remettre à zéro les thèmes masqués et affinités',
                            isDark: isDark,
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
                    _sectionLabel('Administration', isDark),
                    _card(
                      isDark: isDark,
                      cardColor: cardColor,
                      dividerColor: dividerColor,
                      child: Column(
                        children: [
                          _settingsTile(
                            icon: Icons.admin_panel_settings_rounded,
                            iconColor: const Color(0xFFE67E22),
                            title: 'Validation des enseignants',
                            subtitle: 'Examiner les demandes et justificatifs',
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: textSecondary,
                              size: 20,
                            ),
                            isDark: isDark,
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
                          Divider(height: 1, color: dividerColor),
                          _settingsTile(
                            icon: Icons.newspaper_rounded,
                            iconColor: const Color(0xFF0D9488),
                            title: 'Sources Médias & Curation',
                            subtitle: 'Gérer les médias partenaires et fiches',
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: textSecondary,
                              size: 20,
                            ),
                            isDark: isDark,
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
                          Divider(height: 1, color: dividerColor),
                          _settingsTile(
                            icon: Icons.star_rate_rounded,
                            iconColor: const Color(0xFFF59E0B),
                            title: 'Avis & Satisfaction utilisateurs',
                            subtitle: 'Consulter les notes et suggestions reçues',
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: textSecondary,
                              size: 20,
                            ),
                            isDark: isDark,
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
                  _sectionLabel('Apparence', isDark),
                  _card(
                    key: _keyAppearanceCard,
                    isDark: isDark,
                    cardColor: cardColor,
                    dividerColor: dividerColor,
                    child: _settingsTile(
                      icon: isDark
                          ? Icons.dark_mode_rounded
                          : Icons.light_mode_rounded,
                      iconColor: isDark
                          ? const Color(0xFF6C63FF)
                          : const Color(0xFFF39C12),
                      title: 'Thème',
                      subtitle: isDark ? 'Mode sombre' : 'Mode clair',
                      isDark: isDark,
                      trailing: Switch(
                        value: isDark,
                        activeThumbColor: Colors.white,
                        activeTrackColor: primary,
                        inactiveThumbColor: isDark
                            ? Colors.grey[400]
                            : Colors.grey[600],
                        inactiveTrackColor: isDark
                            ? const Color(0xFF2C2C35)
                            : const Color(0xFFE2E8F0),
                        trackOutlineColor:
                            WidgetStateProperty.resolveWith<Color?>((states) {
                              if (states.contains(WidgetState.selected)) {
                                return Colors.transparent;
                              }
                              return isDark
                                  ? Colors.grey[700]
                                  : Colors.grey[400];
                            }),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (val) => themeProvider.toggleTheme(
                          val ? ThemeMode.dark : ThemeMode.light,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _sectionLabel('Concentration', isDark),
                  _card(
                    key: _keyFocusCard,
                    isDark: isDark,
                    cardColor: cardColor,
                    dividerColor: dividerColor,
                    child: Column(
                      children: [
                        _settingsTile(
                          icon: Icons.center_focus_strong_rounded,
                          iconColor: const Color(0xFF3498DB),
                          title: 'Mode Focus',
                          subtitle: themeProvider.isFocusMode
                              ? (themeProvider.notificationsSilenced
                                    ? 'Actif — notifications silencieuses et fil en pause'
                                    : 'Actif — fil en pause (accordez "Ne pas déranger")')
                              : 'Plein écran, silence des distractions et pause du fil social',
                          isDark: isDark,
                          trailing: Switch(
                            value: themeProvider.isFocusMode,
                            activeThumbColor: Colors.white,
                            activeTrackColor: primary,
                            inactiveThumbColor: isDark
                                ? Colors.grey[400]
                                : Colors.grey[600],
                            inactiveTrackColor: isDark
                                ? const Color(0xFF2C2C35)
                                : const Color(0xFFE2E8F0),
                            trackOutlineColor:
                                WidgetStateProperty.resolveWith<Color?>((
                                  states,
                                ) {
                                  if (states.contains(WidgetState.selected)) {
                                    return Colors.transparent;
                                  }
                                  return isDark
                                      ? Colors.grey[700]
                                      : Colors.grey[400];
                                }),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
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
                          Divider(height: 1, color: dividerColor),
                          _settingsTile(
                            icon: Icons.notifications_off_outlined,
                            iconColor: const Color(0xFFE67E22),
                            title: 'Autoriser le silence',
                            subtitle: 'Accès "Ne pas déranger" requis',
                            isDark: isDark,
                            onTap: () =>
                                _openNotificationPermissionSettings(context),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _sectionLabel('Alarmes', isDark),
                  _card(
                    key: _keyAlarmsCard,
                    isDark: isDark,
                    cardColor: cardColor,
                    dividerColor: dividerColor,
                    child: Column(
                      children: [
                        _settingsTile(
                          icon: Icons.alarm_rounded,
                          iconColor: const Color(0xFF9B59B6),
                          title: 'Sonnerie',
                          subtitle: _getSoundDisplayName(
                            themeProvider.alarmSound,
                          ),
                          isDark: isDark,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () =>
                                    _togglePreview(themeProvider.alarmSound),
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: primary.withValues(alpha: 0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _isPlaying &&
                                            _playingSound ==
                                                themeProvider.alarmSound
                                        ? Icons.stop_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 20,
                                    color: primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: textSecondary,
                                size: 20,
                              ),
                            ],
                          ),
                          onTap: () =>
                              _showSoundSelectorDialog(context, themeProvider),
                        ),
                        if (Platform.isAndroid) ...[
                          Divider(height: 1, color: dividerColor),
                          _settingsTile(
                            icon: _batteryExempted
                                ? Icons.battery_charging_full_rounded
                                : Icons.battery_alert_rounded,
                            iconColor: _batteryExempted
                                ? const Color(0xFF2ECC71)
                                : const Color(0xFFE74C3C),
                            title: 'Optimisation batterie',
                            subtitle: _batteryExempted
                                ? 'Non bloquée par la batterie ✓'
                                : 'Désactiver pour que les alarmes sonnent',
                            isDark: isDark,
                            trailing: _batteryExempted
                                ? Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFF2ECC71,
                                      ).withValues(alpha: 0.12),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF2ECC71),
                                      size: 18,
                                    ),
                                  )
                                : TextButton(
                                    onPressed: () =>
                                        _showBatteryOptimizationDialog(context),
                                    style: TextButton.styleFrom(
                                      backgroundColor: primary.withValues(
                                        alpha: 0.1,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 8,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: Text(
                                      'Configurer',
                                      style: TextStyle(
                                        color: primary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                      ),
                                    ),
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
                  _sectionLabel('À propos & Légal', isDark),
                  _card(
                    isDark: isDark,
                    cardColor: cardColor,
                    dividerColor: dividerColor,
                    child: Column(
                      children: [
                        _settingsTile(
                          icon: Icons.info_outline_rounded,
                          iconColor: const Color(0xFF4A90D9),
                          title: 'Ngenou',
                          subtitle:
                              'Version ${AppUpdateService.currentVersionName} • Par Yamga Mokube Franck Daniel',
                          isDark: isDark,
                        ),
                        Divider(height: 1, color: dividerColor),
                        _settingsTile(
                          icon: Icons.system_update_rounded,
                          iconColor: const Color(0xFF38BDF8),
                          title: 'Mise à jour de l\'application',
                          subtitle: 'Vérifier les nouvelles versions',
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: textSecondary,
                            size: 20,
                          ),
                          isDark: isDark,
                          onTap: () => AppUpdateService.checkForUpdate(
                            context,
                            isManual: true,
                          ),
                        ),
                        Divider(height: 1, color: dividerColor),
                        _settingsTile(
                          icon: Icons.privacy_tip_outlined,
                          iconColor: const Color(0xFF10B981),
                          title: 'Politique de Confidentialité',
                          subtitle: 'Traitement des données, IA, RGPD & Stores',
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: textSecondary,
                            size: 20,
                          ),
                          isDark: isDark,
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
                        Divider(height: 1, color: dividerColor),
                        _settingsTile(
                          icon: Icons.gavel_rounded,
                          iconColor: const Color(0xFF6C63FF),
                          title: "Conditions Générales d'Utilisation (CGU)",
                          subtitle:
                              "Règles d'utilisation du tuteur et services Ngenou",
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: textSecondary,
                            size: 20,
                          ),
                          isDark: isDark,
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
                  _sectionLabel('Aide & Découverte', isDark),
                  _card(
                    key: _keyHelpCard,
                    isDark: isDark,
                    cardColor: cardColor,
                    dividerColor: dividerColor,
                    child: Column(
                      children: [
                        _settingsTile(
                          icon: Icons.rocket_launch_rounded,
                          iconColor: const Color(0xFF6C63FF),
                          title: "Revoir l'introduction",
                          subtitle:
                              "Relancer la visite guidée et les conseils Ngenou",
                          isDark: isDark,
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: textSecondary,
                            size: 20,
                          ),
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
                        Divider(height: 1, color: dividerColor),
                        _settingsTile(
                          icon: Icons.checklist_rounded,
                          iconColor: const Color(0xFF10B981),
                          title: "Réinitialiser la checklist 'Premiers pas'",
                          subtitle:
                              "Réafficher la carte des objectifs sur le tableau de bord",
                          isDark: isDark,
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
                                  behavior: SnackBarBehavior.floating,
                                  duration: Duration(seconds: 3),
                                ),
                              );
                            }
                          },
                        ),
                        Divider(height: 1, color: dividerColor),
                        _settingsTile(
                          icon: Icons.school_rounded,
                          iconColor: const Color(0xFFE67E22),
                          title: "Relancer toutes les visites guidées",
                          subtitle:
                              "Réactiver les bulles d'aide interactives sur tous les écrans",
                          isDark: isDark,
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: textSecondary,
                            size: 20,
                          ),
                          onTap: () async {
                            await TutorialService.resetAll();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    "Toutes les visites guidées ont été réinitialisées !",
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                  duration: Duration(seconds: 3),
                                ),
                              );
                              _startTutorial();
                            }
                          },
                        ),
                        Divider(height: 1, color: dividerColor),
                        _settingsTile(
                          icon: Icons.rate_review_rounded,
                          iconColor: const Color(0xFFF59E0B),
                          title: "Donner mon avis sur l'application",
                          subtitle:
                              "Notez Ngenou et partagez vos idées d'amélioration",
                          isDark: isDark,
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: textSecondary,
                            size: 20,
                          ),
                          onTap: _openAppFeedbackSheet,
                        ),
                      ],
                    ),
                  ),
                  if (user != null) ...[
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _handleLogout,
                        icon: const Icon(
                          Icons.logout_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        label: const Text(
                          'Se déconnecter',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE74C3C),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shadowColor: const Color(
                            0xFFE74C3C,
                          ).withValues(alpha: 0.35),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _handleDeleteAccount,
                        icon: const Icon(
                          Icons.delete_forever_rounded,
                          color: Color(0xFFE74C3C),
                          size: 20,
                        ),
                        label: const Text(
                          'Supprimer définitivement mon compte',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: Color(0xFFE74C3C),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(
                            color: Color(0xFFE74C3C),
                            width: 1.2,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 48),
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

  Widget _sectionLabel(String label, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10, top: 6),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 12,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.28)
                  : Colors.black.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.3,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.42)
                  : Colors.black.withValues(alpha: 0.38),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({
    Key? key,
    required bool isDark,
    required Color cardColor,
    required Color dividerColor,
    required Widget child,
  }) {
    return Container(
      key: key,
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.28)
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
          if (!isDark)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _avatarFallback(Color primary) {
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [primary, primary.withValues(alpha: 0.65)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _username.isNotEmpty ? _username[0].toUpperCase() : 'A',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 23,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _settingsTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool isDark,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: iconColor.withValues(alpha: 0.16)),
                ),
                child: Icon(icon, size: 20, color: iconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: isDark ? Colors.white : const Color(0xFF15151C),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.45)
                            : Colors.black.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 10), trailing],
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required Widget icon,
    required Color color,
    VoidCallback? onPressed,
  }) {
    final disabled = onPressed == null;
    return ElevatedButton.icon(
      onPressed: onPressed,
      icon: icon,
      label: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          color: Colors.white,
        ),
      ),
      style:
          ElevatedButton.styleFrom(
            backgroundColor: disabled ? color.withValues(alpha: 0.35) : color,
            foregroundColor: Colors.white,
            elevation: 0,
            shadowColor: color.withValues(alpha: 0.4),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ).copyWith(
            elevation: WidgetStateProperty.resolveWith(
              (states) =>
                  disabled ? 0 : (states.contains(WidgetState.pressed) ? 0 : 2),
            ),
          ),
    );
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Text(
            'Silence des notifications',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
          ),
          content: const Text(
            'Pour bloquer WhatsApp, Facebook et les autres distractions, '
            'autorisez Ngenou à gérer le mode « Ne pas déranger ».\n\n'
            'Votre réglage précédent sera restauré à la désactivation du mode Focus.',
            style: TextStyle(height: 1.4),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Plus tard'),
            ),
            ElevatedButton(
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

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.battery_alert_rounded,
                color: Theme.of(ctx).colorScheme.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Alarmes bloquées ?',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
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
                style: const TextStyle(fontSize: 13.5),
              ),
              const SizedBox(height: 14),
              // Étape 1 : exemption Android standard
              _guideStep(
                '1',
                'Exemption Android',
                'Appuie sur "Désactiver l\'optimisation" ci-dessous pour que Android autorise les alarmes en veille.',
                Theme.of(ctx).primaryColor,
              ),
              if (guide != null) ...[
                const SizedBox(height: 8),
                _guideStep(
                  '2',
                  guide['title']!,
                  guide['steps']!,
                  Theme.of(ctx).colorScheme.error,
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
          ElevatedButton.icon(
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

  Widget _guideStep(String num, String title, String content, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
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
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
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
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: color,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  content,
                  style: const TextStyle(fontSize: 12.5, height: 1.45),
                ),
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

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Votre avis compte !',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const Text(
                    'Notez votre expérience et proposez des améliorations pour Ngenou.',
                    style: TextStyle(fontSize: 13, color: Colors.grey),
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
                                color: const Color(0xFFF59E0B),
                              ),
                            );
                          }),
                        ),
                        Text(
                          ratingLabel(rating),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Catégorie',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: categories.entries.map((e) {
                      final selected = category == e.key;
                      return ChoiceChip(
                        label: Text(e.value),
                        selected: selected,
                        onSelected: (_) =>
                            setSheetState(() => category = e.key),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: commentCtrl,
                    minLines: 3,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Votre commentaire ou suggestion',
                      hintText:
                          'Dites-nous ce que vous aimez ou ce que nous pouvons améliorer...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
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
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text('$e')),
                                  );
                                }
                              }
                            },
                      icon: submitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: Text(
                        submitting ? 'Envoi en cours...' : 'Envoyer mon avis',
                      ),
                    ),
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
